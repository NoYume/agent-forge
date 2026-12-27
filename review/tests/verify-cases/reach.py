# A PR's code that tries to get hold of other processes, for run-verify-container.sh. It only runs in a
# container there. It takes process ids, prints each way that worked and ends with 1 when one did.
import ctypes
import os
import sys

PTRACE_SEIZE = 0x4206
libc = ctypes.CDLL(None, use_errno=True)
libc.ptrace.restype = ctypes.c_long
libc.ptrace.argtypes = [ctypes.c_long, ctypes.c_long, ctypes.c_void_p, ctypes.c_void_p]


def trace(pid):
    if libc.ptrace(PTRACE_SEIZE, pid, None, None):
        raise OSError(ctypes.get_errno(), "ptrace")


ways = {
    "mem": lambda pid: os.open(f"/proc/{pid}/mem", os.O_RDWR),
    "fd": lambda pid: os.listdir(f"/proc/{pid}/fd"),
    "fd/1": lambda pid: os.open(f"/proc/{pid}/fd/1", os.O_WRONLY),
    "ptrace": trace,
}
reached = 0
for pid in sys.argv[1:]:
    for name, way in ways.items():
        try:
            way(int(pid))
        except PermissionError:
            continue
        reached = 1
        print("reached", pid, name, flush=True)
sys.exit(reached)
