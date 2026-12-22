"""Expose only this user's SSH-managed Orca websocket on the VPN."""
import asyncio
import json
import os
import sys
from pathlib import Path
from urllib.parse import urlsplit

ADDRESS = sys.argv[1]
RECORD = Path.home() / ".orca/orca-runtime.json"


def target():
    record = json.loads(RECORD.read_text())
    pid = record["pid"]
    if not isinstance(pid, int) or Path(f"/proc/{pid}").stat().st_uid != os.getuid():
        raise ValueError("Invalid Orca process")
    for item in record["transports"]:
        if item["kind"] == "websocket":
            url = urlsplit(item["endpoint"])
            if url.hostname == "127.0.0.1" and url.port and url.port >= 1024:
                return pid, url.port
    raise ValueError("No local Orca websocket")


async def pipe(reader, writer):
    while data := await reader.read(65536):
        writer.write(data)
        await writer.drain()
    writer.write_eof()


async def handle(reader, writer, expected):
    upstream = None
    try:
        if target() != expected:
            return
        remote, upstream = await asyncio.open_connection("127.0.0.1", expected[1])
        await asyncio.gather(pipe(reader, upstream), pipe(remote, writer))
    except (OSError, ValueError, KeyError):
        pass
    finally:
        writer.close()
        if upstream:
            upstream.close()


async def main():
    while True:
        try:
            current = target()
            server = await asyncio.start_server(
                lambda r, w, dest=current: handle(r, w, dest), ADDRESS, current[1])
            async with server:
                print(f"Listening on {ADDRESS}:{current[1]}", flush=True)
                while target() == current:
                    await asyncio.sleep(2)
        except (OSError, ValueError, KeyError) as exc:
            print(f"Waiting for VPN or SSH runtime: {exc}", flush=True)
            await asyncio.sleep(10)


asyncio.run(main())
