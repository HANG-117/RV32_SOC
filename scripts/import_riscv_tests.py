#!/usr/bin/env python3
"""将 riscv-tests (rv32ui / rv32um / rv32mi) 编译为 rv32_soc 统一内存 ELF。

用法：
    python3 scripts/import_riscv_tests.py [--src third_party/riscv-tests]
"""
from __future__ import annotations

import argparse
import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

RVTEST_HEADER = r"""
#ifndef RV32_SOC_RISCV_TEST_H
#define RV32_SOC_RISCV_TEST_H

#define TESTNUM x28

#define RVTEST_RV32U
#define RVTEST_RV64U
#define RVTEST_RV32M
#define RVTEST_RV64M

#define RVTEST_CODE_BEGIN \
  .section .text.init; \
  .globl _start; \
_start:

#define RVTEST_CODE_END

#define RVTEST_PASS \
  li t0, 0x10001000; \
  sw zero, 0(t0); \
1: j 1b

#define RVTEST_FAIL \
  slli a0, TESTNUM, 1; \
  ori  a0, a0, 1; \
  li   t0, 0x10001000; \
  sw   a0, 0(t0); \
1: j 1b

#define RVTEST_DATA_BEGIN \
  .align 4; \
  .global begin_signature; \
begin_signature:

#define RVTEST_DATA_END \
  .align 4; \
  .global end_signature; \
end_signature:

#endif
"""


def main() -> int:
    ap = argparse.ArgumentParser(description="Compile riscv-tests into build/sw/")
    ap.add_argument("--src", type=Path, default=ROOT / "third_party" / "riscv-tests",
                    help="Path to riscv-tests repository root")
    ap.add_argument("--suites", nargs="+", default=["rv32ui", "rv32um"],
                    help="ISA suites to compile (default: rv32ui rv32um)")
    ap.add_argument("--prefix", default=os.environ.get("RISCV_PREFIX", "riscv64-unknown-elf-"))
    args = ap.parse_args()

    isa_dir = args.src / "isa"
    macros_dir = isa_dir / "macros" / "scalar"
    if not macros_dir.is_dir():
        print(f"error: riscv-tests not found at {args.src} (clone https://github.com/riscv-software-src/riscv-tests into third_party/riscv-tests)",
              file=sys.stderr)
        return 1

    out_dir = ROOT / "build" / "sw"
    out_dir.mkdir(parents=True, exist_ok=True)
    link_ld = ROOT / "sw" / "common" / "link.ld"
    cc = f"{args.prefix}gcc"

    count = 0
    with tempfile.TemporaryDirectory(prefix="rv32_soc_isa_") as tmp:
        env_dir = Path(tmp)
        (env_dir / "riscv_test.h").write_text(RVTEST_HEADER.lstrip(), encoding="utf-8")

        for suite in args.suites:
            suite_dir = isa_dir / suite
            rv64_buddy = isa_dir / suite.replace("rv32", "rv64")
            if not suite_dir.is_dir():
                print(f"warning: suite directory missing: {suite_dir}", file=sys.stderr)
                continue
            for src in sorted(suite_dir.glob("*.S")):
                if src.name == "Makefrag":
                    continue
                name = f"{suite}-p-{src.stem}"
                elf = out_dir / f"{name}.elf"
                cmd = [
                    cc,
                    "-march=rv32im_zicsr_zifencei",
                    "-mabi=ilp32",
                    "-static",
                    "-mcmodel=medany",
                    "-fvisibility=hidden",
                    "-nostdlib",
                    "-nostartfiles",
                    f"-I{env_dir}",
                    f"-I{macros_dir}",
                    f"-I{suite_dir}",
                ]
                if rv64_buddy.is_dir():
                    cmd.append(f"-I{rv64_buddy}")
                cmd += [f"-T{link_ld}", "-Wl,--no-warn-rwx-segments", str(src), "-o", str(elf)]
                res = subprocess.run(cmd, capture_output=True, text=True)
                if res.returncode != 0:
                    print(f"failed to compile {name}:\n{res.stderr}", file=sys.stderr)
                    return res.returncode
                count += 1
                print(f"  compiled {name}")

    print(f"compiled {count} ISA tests into {out_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
