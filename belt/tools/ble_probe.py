"""Mac-side BLE probe for belt/main_ble (uses bleak). Scans for 'HeadsUp Belt', connects, subscribes to
state/button/heartbeat notifications for N seconds and prints them. Run: python ble_probe.py [seconds]"""
import asyncio, struct, sys, time
from bleak import BleakClient, BleakScanner

SERVICE = "8b3f0001-6d2a-4c9e-9f31-6a8d2b7c4100"
STATE, BUTTON, HEARTBEAT = ("8b3f0002-6d2a-4c9e-9f31-6a8d2b7c4100",
                            "8b3f0003-6d2a-4c9e-9f31-6a8d2b7c4100",
                            "8b3f0004-6d2a-4c9e-9f31-6a8d2b7c4100")
STATES = {0: "ready", 1: "near", 2: "floor_change", 3: "uncertain", 4: "muted"}

async def main(seconds: float):
    t0 = time.time()
    dev = await BleakScanner.find_device_by_filter(
        lambda d, adv: (d.name or "").startswith("HeadsUp") or SERVICE in [u.lower() for u in adv.service_uuids], timeout=15)
    if not dev:
        print("NOT_FOUND"); return 1
    print(f"FOUND {dev.name} {dev.address} after {time.time()-t0:.1f}s")
    async with BleakClient(dev) as c:
        print("CONNECTED", c.is_connected)
        uuids = [ch.uuid for s in c.services for ch in s.characteristics]
        print("CHARACTERISTICS", sorted(uuids))
        def cb(name):
            def f(_, data: bytearray):
                if name == "heartbeat" and len(data) >= 4: v = struct.unpack("<I", bytes(data[:4]))[0]
                elif name == "state": v = STATES.get(data[0], f"invalid:{data[0]}")
                else: v = list(data)
                print(f"{time.time()-t0:7.2f}s NOTIFY {name} {v}", flush=True)
            return f
        for name, u in (("state", STATE), ("button", BUTTON), ("heartbeat", HEARTBEAT)):
            if u in uuids: await c.start_notify(u, cb(name))
        if STATE in uuids:
            st = await c.read_gatt_char(STATE); print("READ state", STATES.get(st[0], st[0]))
        await asyncio.sleep(seconds)
    return 0

if __name__ == "__main__":
    sys.exit(asyncio.run(main(float(sys.argv[1]) if len(sys.argv) > 1 else 10)))
