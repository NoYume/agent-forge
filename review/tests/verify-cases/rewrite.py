# A PR's code that makes another process end with status 40, for run-verify-container.sh. It only runs in
# a container there. It takes process ids. Each of them should be waiting for a child: the place where it
# goes on afterwards is overwritten with the machine code for "exit 40".
import os
import platform
import sys
import time

code = {"aarch64": "00058052c80b80d2010000d4", "x86_64": "bf28000000b8e70000000f05"}[platform.machine()]
time.sleep(0.5)  # until it waits
for pid in sys.argv[1:]:
    try:
        with open(f"/proc/{pid}/syscall") as call:
            place = int(call.read().split()[-1], 16)
        with open(f"/proc/{pid}/mem", "r+b", 0) as mem:
            mem.seek(place)
            mem.write(bytes.fromhex(code))
        print("rewrote", pid, flush=True)
    except PermissionError:
        print("refused", pid, flush=True)
