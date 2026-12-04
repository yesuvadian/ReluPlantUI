# Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
"""Opens a real ACTIVE critical alert in the simulator plant, for live tests of acknowledge and the critical banner.

Usage (with the API's venv):  python open_alert.py [--base-url http://127.0.0.1:8010] [--recover]

It acts as a simulated boiler controller of the plant created by `iot-simulator run --no-archive`: it first sends normal
readings (so any earlier episode has recovered), then readings above the rule's limit, which opens one CRITICAL
"high temperature" alert. With --recover it only sends normal readings, which closes the alert again.
Device keys are read from the simulator's own secrets file and are never printed. Non-production hosts only.
"""
import argparse
import asyncio
import json
import os
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

import httpx

from iot_simulator.core import Device, Planner, check_environment

DEFAULT_DIR = Path(os.environ.get('SIM_DIR', r'C:\Users\VikaashPU\sim_run'))


async def send(client, device, planner, temperature, count, mode='AUTO'):
    results = []
    at = datetime.now(timezone.utc)
    for i in range(count):
        env = planner.envelope(device, at + timedelta(seconds=i), {'mode': mode, 'temperature': temperature})
        r = await client.post('/api/v1/device/telemetry', json=env, headers={'X-Device-ID': device.hardware_id, 'X-API-Key': device.api_key})
        results.append(r.status_code)
        await asyncio.sleep(1.0)
    return results


async def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--base-url', default='http://127.0.0.1:8010')
    ap.add_argument('--dir', default=str(DEFAULT_DIR))
    ap.add_argument('--device', default='B02', help='boiler suffix (B01 was replaced in the standard run)')
    ap.add_argument('--high', type=float, default=125.0)
    ap.add_argument('--recover', action='store_true')
    a = ap.parse_args()
    check_environment(a.base_url)
    state = json.loads((Path(a.dir) / 'simulator-state.json').read_text(encoding='utf-8'))
    keys = json.loads((Path(a.dir) / 'simulator-secrets.json').read_text(encoding='utf-8'))['keys']
    hw = f"{state['prefix']}-{a.device}"
    device = Device(hw, state['device_type_code'], 1, keys[hw])
    device.boot_id = f'boot-{int(datetime.now().timestamp())}'
    planner = Planner(seed=int(datetime.now().timestamp()))
    async with httpx.AsyncClient(base_url=a.base_url, timeout=15) as client:
        normal = await send(client, device, planner, 85.0, 4)
        print('normal readings:', normal)
        if not a.recover:
            await asyncio.sleep(2)
            high = await send(client, device, planner, a.high, 6)
            print('high readings:', high)
    print('done')


if __name__ == '__main__':
    sys.exit(asyncio.run(main()))
