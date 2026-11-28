#!/usr/bin/env python3
"""
STM32Link Laptop Bridge Server
Architecture:
  [ STM32 ] <--- USB (COM/UART) ---> [ Laptop (Python Server) ] <--- Hotspot ---> [ App iPhone ]

Supports:
  - Realtime WebSocket server on port 8765 (ws://<laptop-ip>:8765/ws)
  - Remote COM port listing, opening, closing, and baudrate switching from iPhone
  - Flexible UART parsing: JSON ({"temp":28.5,"hum":64}) and Key=Value (TEMP=28.5,HUM=64)
  - Built-in STM32 Mock Simulator (--mock or toggleable from iPhone)
"""

import argparse
import asyncio
import json
import math
import random
import re
import socket
import threading
import time
from typing import Dict, List, Optional, Set

import serial
import serial.tools.list_ports
import websockets

KEY_VAL_REGEX = re.compile(r"([A-Za-z][A-Za-z0-9_]{0,19})\s*[:=]\s*([-+]?\d+(?:\.\d+)?)")


def parse_uart_line(raw: str) -> Dict[str, float]:
    text = raw.strip()
    if not text:
        return {}
    if text.startswith("{"):
        try:
            obj = json.loads(text)
            if isinstance(obj, dict):
                out: Dict[str, float] = {}
                for k, v in obj.items():
                    if isinstance(v, (int, float)) and not isinstance(v, bool):
                        out[str(k).upper()] = float(v)
                    elif isinstance(v, bool):
                        out[str(k).upper()] = 1.0 if v else 0.0
                if out:
                    return out
        except Exception:
            pass

    parsed: Dict[str, float] = {}
    for key, val in KEY_VAL_REGEX.findall(text):
        try:
            parsed[key.upper()] = float(val)
        except ValueError:
            pass
    return parsed


def list_com_ports() -> List[str]:
    return [p.device for p in serial.tools.list_ports.comports()]


def get_local_ipv4_addresses() -> List[str]:
    ips: Set[str] = set()
    try:
        hostname = socket.gethostname()
        for info in socket.getaddrinfo(hostname, None, socket.AF_INET):
            ip = info[4][0]
            if not ip.startswith("127."):
                ips.add(ip)
    except Exception:
        pass
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("8.8.8.8", 80))
        ip = s.getsockname()[0]
        if not ip.startswith("127."):
            ips.add(ip)
        s.close()
    except Exception:
        pass
    return sorted(ips)


class STM32Bridge:
    def __init__(self, loop: asyncio.AbstractEventLoop):
        self.loop = loop
        self.clients: Set = set()
        self.ser: Optional[serial.Serial] = None
        self.serial_thread: Optional[threading.Thread] = None
        self.stop_serial_event = threading.Event()
        self.mock_task: Optional[asyncio.Task] = None

        self.port_name: str = ""
        self.baudrate: int = 115200
        self.mock_mode: bool = False
        self.mock_state: Dict[str, float] = {
            "PWM1": 0.0,
            "PWM2": 90.0,
            "LED1": 0.0,
            "LED2": 0.0,
            "RELAY1": 0.0,
            "RELAY2": 0.0,
        }

    @property
    def is_serial_connected(self) -> bool:
        if self.mock_mode:
            return True
        return self.ser is not None and self.ser.is_open

    def status_payload(self, message: str = "") -> Dict:
        return {
            "type": "status",
            "serial_connected": self.is_serial_connected,
            "port": "MOCK" if self.mock_mode else self.port_name,
            "baudrate": self.baudrate,
            "mock_mode": self.mock_mode,
            "ports": list_com_ports(),
            "message": message,
        }

    async def broadcast(self, payload: Dict):
        if not self.clients:
            return
        msg = json.dumps(payload, ensure_ascii=False)
        stale = []
        for ws in list(self.clients):
            try:
                await ws.send(msg)
            except Exception:
                stale.append(ws)
        for ws in stale:
            self.clients.discard(ws)

    def broadcast_threadsafe(self, payload: Dict):
        asyncio.run_coroutine_threadsafe(self.broadcast(payload), self.loop)

    async def close_serial(self, notify: bool = True):
        self.stop_serial_event.set()
        if self.mock_task and not self.mock_task.done():
            self.mock_task.cancel()
            try:
                await self.mock_task
            except asyncio.CancelledError:
                pass
        self.mock_task = None
        self.mock_mode = False

        if self.ser is not None:
            try:
                self.ser.close()
            except Exception:
                pass
            self.ser = None

        self.port_name = ""
        if notify:
            await self.broadcast(self.status_payload("Đã đóng kết nối STM32 UART."))

    async def open_serial(self, port: str, baudrate: int = 115200, mock: bool = False):
        await self.close_serial(notify=False)
        self.baudrate = int(baudrate)

        if mock:
            self.mock_mode = True
            self.port_name = "MOCK"
            self.mock_task = asyncio.create_task(self._run_mock_stm32())
            print(f"[STM32] Started MOCK simulator @ {self.baudrate} bps")
            await self.broadcast(self.status_payload("Đã bật chế độ giả lập STM32 (Mock Mode)."))
            return

        if not port:
            await self.broadcast({"type": "error", "message": "Chưa chọn cổng COM."})
            return

        try:
            self.ser = serial.Serial(port=port, baudrate=self.baudrate, timeout=0.2)
            self.port_name = port
            self.stop_serial_event.clear()
            self.serial_thread = threading.Thread(target=self._serial_reader_loop, daemon=True)
            self.serial_thread.start()
            print(f"[STM32] Opened {port} @ {self.baudrate} bps")
            await self.broadcast(self.status_payload(f"Đã mở cổng {port} @ {self.baudrate} bps."))
        except Exception as exc:
            self.ser = None
            self.port_name = ""
            err_msg = f"Không mở được cổng {port}: {exc}"
            print(f"[ERROR] {err_msg}")
            await self.broadcast({"type": "error", "message": err_msg})
            await self.broadcast(self.status_payload())

    def _serial_reader_loop(self):
        while not self.stop_serial_event.is_set() and self.ser and self.ser.is_open:
            try:
                raw_bytes = self.ser.readline()
                if not raw_bytes:
                    continue
                line = raw_bytes.decode("utf-8", errors="replace").strip()
                if not line:
                    continue
                parsed = parse_uart_line(line)
                print(f"[RX <- {self.port_name}] {line}")
                self.broadcast_threadsafe({
                    "type": "rx",
                    "raw": line,
                    "parsed": parsed,
                    "ts": time.time(),
                })
            except Exception as exc:
                if not self.stop_serial_event.is_set():
                    print(f"[SERIAL ERROR] {exc}")
                    self.broadcast_threadsafe({"type": "error", "message": f"Lỗi đọc UART: {exc}"})
                    break

    async def _run_mock_stm32(self):
        """Gia lap board sac PV (B-G474E-DPOW1): cung dinh dang dong log_status() cua firmware, 1 dong/giay."""
        t = 0
        vbat = 12.30
        try:
            while self.mock_mode:
                cloud = (t // 45) % 3 == 2                    # cu ~2 phut co 45 s may che
                g = max(0, int((180 if cloud else 700) + 60 * math.sin(t / 20.0) + random.uniform(-10, 10)))
                voc_check = t % 60 == 59                        # firmware dung boost 100 ms moi 60 s de do Voc
                charging = g > 120 and not voc_check
                ppv = 15.0 * g / 1000.0 * 0.75 if charging else 0.0
                vpv = (5.55 + random.uniform(-0.05, 0.05)) if charging else 6.6 * min(1.0, 0.85 + g / 4000.0)
                ipv = ppv / vpv if charging else 0.0
                d = 2524 + random.randint(-20, 20) if charging else 2524
                vbat = min(14.4, vbat + (0.00005 * ppv if charging else -0.00003))
                soc = max(0, min(100, int((vbat - 11.70) / (12.82 - 11.70) * 100)))
                line = (f"Vpv={int(vpv * 1000)}mV Ipv={int(ipv * 1000)}mA Ppv={int(ppv * 1000)}mW d={d} "
                        f"Vbat={int(vbat * 1000)}mV {'BULK' if charging else 'OFF'} SOC={soc} SAFE=0x00 G={g}W/m2 "
                        f"| SW1=0 NA1=0 VR=0 | OUT(PA4=0 PA5={1 if soc <= 30 else 0} PA6=0 PC0={1 if g > 120 else 0})")
                await self.broadcast({
                    "type": "rx",
                    "raw": line,
                    "parsed": parse_uart_line(line),
                    "ts": time.time(),
                })
                t += 1
                await asyncio.sleep(1.0)
        except asyncio.CancelledError:
            pass

    async def write_uart(self, data: str, suffix: str = "\n"):
        if not self.is_serial_connected:
            await self.broadcast({"type": "error", "message": "Chưa mở cổng COM (hoặc bật Mock Mode) trên Laptop."})
            return

        payload = data + suffix
        if self.mock_mode:
            print(f"[TX -> MOCK] {data}")
            await self._handle_mock_command(data)
            return

        try:
            assert self.ser is not None
            self.ser.write(payload.encode("utf-8"))
            self.ser.flush()
            print(f"[TX -> {self.port_name}] {data}")
        except Exception as exc:
            await self.broadcast({"type": "error", "message": f"Lỗi ghi UART: {exc}"})

    async def _handle_mock_command(self, cmd: str):
        upper = cmd.strip().upper()
        if upper == "STOP":
            for k in list(self.mock_state.keys()):
                self.mock_state[k] = 0.0
            reply = "ACK: EMERGENCY STOP EXECUTED (ALL=0)"
        elif upper == "PING":
            reply = "PONG: STM32_MOCK_READY"
        elif upper in ("STATUS", "READ_ALL"):
            reply = (
                f"STATUS: LED1={int(self.mock_state['LED1'])} "
                f"RELAY1={int(self.mock_state['RELAY1'])} "
                f"PWM1={int(self.mock_state['PWM1'])} "
                f"PWM2={int(self.mock_state['PWM2'])}"
            )
        else:
            parsed = parse_uart_line(upper)
            for k, v in parsed.items():
                self.mock_state[k] = v
            reply = f"ACK: {cmd}"

        await self.broadcast({
            "type": "rx",
            "raw": reply,
            "parsed": parse_uart_line(reply),
            "ts": time.time(),
        })

    async def handle_client(self, websocket):
        self.clients.add(websocket)
        peer = websocket.remote_address
        print(f"[WS] iPhone connected: {peer}")
        await websocket.send(json.dumps(self.status_payload("Đã kết nối tới STM32Link Python Server."), ensure_ascii=False))

        try:
            async for message in websocket:
                try:
                    req = json.loads(message)
                except Exception:
                    await self.write_uart(str(message))
                    continue

                msg_type = req.get("type", "")
                if msg_type == "ping":
                    await websocket.send(json.dumps({"type": "pong", "ts": req.get("ts")}))
                elif msg_type == "list_ports":
                    await websocket.send(json.dumps(self.status_payload(), ensure_ascii=False))
                elif msg_type == "serial_connect":
                    await self.open_serial(
                        port=str(req.get("port", "")),
                        baudrate=int(req.get("baudrate", 115200)),
                        mock=bool(req.get("mock", False)),
                    )
                elif msg_type == "serial_disconnect":
                    await self.close_serial(notify=True)
                elif msg_type == "send":
                    await self.write_uart(
                        data=str(req.get("data", "")),
                        suffix=str(req.get("suffix", "\n")),
                    )
        except websockets.exceptions.ConnectionClosed:
            pass
        finally:
            self.clients.discard(websocket)
            print(f"[WS] iPhone disconnected: {peer}")


async def main():
    parser = argparse.ArgumentParser(description="STM32Link Python COM/UART <-> WebSocket Bridge Server")
    parser.add_argument("--host", default="0.0.0.0", help="Bind address (default: 0.0.0.0)")
    parser.add_argument("--port", type=int, default=8765, help="WebSocket port (default: 8765)")
    parser.add_argument("--com", default="", help="Optional COM port to open immediately (e.g. COM3)")
    parser.add_argument("--baud", type=int, default=115200, help="UART baudrate (default: 115200)")
    parser.add_argument("--mock", action="store_true", help="Start immediately in STM32 Mock Simulator mode")
    args = parser.parse_args()

    loop = asyncio.get_running_loop()
    bridge = STM32Bridge(loop)

    if args.mock:
        await bridge.open_serial(port="MOCK", baudrate=args.baud, mock=True)
    elif args.com:
        await bridge.open_serial(port=args.com, baudrate=args.baud, mock=False)

    ips = get_local_ipv4_addresses()
    ports = list_com_ports()

    print("=" * 62)
    print("  STM32Link Python Bridge Server")
    print("=" * 62)
    print(f"  Listening on : ws://0.0.0.0:{args.port}/ws")
    if ips:
        print("  Laptop IPs (nhap 1 trong cac IP nay vao App iPhone):")
        for ip in ips:
            tag = ""
            if ip.startswith("172.20.10."):
                tag = "  <-- iPhone Personal Hotspot"
            elif ip.startswith("192.168.137."):
                tag = "  <-- Windows Mobile Hotspot"
            print(f"    -> {ip}:{args.port}{tag}")
    else:
        print("  (Chua phat hien IP mang LAN/Hotspot - hay ket noi Hotspot)")
    print(f"  COM ports    : {ports if ports else 'Chua cam mach STM32 (co the bat Mock Mode tu iPhone)'}")
    print("=" * 62)
    print("  Luu y Windows Firewall: Neu iPhone khong noi duoc, hay bam Allow khi Firewall hoi")
    print("  hoac mo cong TCP 8765 trong Windows Defender Firewall.")
    print("=" * 62)

    async with websockets.serve(bridge.handle_client, args.host, args.port, ping_interval=20, ping_timeout=20):
        await asyncio.Future()


if __name__ == "__main__":
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        print("\nServer stopped.")
