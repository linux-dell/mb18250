# NPU

**Status: works on Fedora 45 after one extra step.** The NPU (Intel NPU 3720, "Intel AI
Boost", PCI `8086:ad1d`) passes Intel's driver tests and runs inference through OpenVINO
at its full clock in every power mode. On this laptop it is faster than the integrated
GPU and uses less power.

## Setup

The kernel driver (`intel_vpu`), the firmware and the user-space driver are all in
Fedora. The model compiler is not: Fedora's `intel-npu-driver` package does not include
`libnpu_driver_compiler.so`, so OpenVINO lists the NPU but cannot compile models for it.
Intel ships the library in the `intel-driver-compiler-npu` package of its
[linux-npu-driver](https://github.com/intel/linux-npu-driver/releases) releases, built
for Ubuntu. Take it from the release of the same version as Fedora's driver (1.32.0) and
point `LD_LIBRARY_PATH` at its folder; nothing has to be installed system-wide.

The tests below used the library this way. Running without it was not tried on this
laptop; on a Dell Pro Max 16 Premium with the same Fedora package, compiling fails with
`ZE_RESULT_ERROR_UNSUPPORTED_FEATURE`.

Tested with:

| | Version |
|---|---|
| Kernel | 7.3.9 |
| BIOS | 2.5.0 |
| `intel-npu-firmware` | 20261124 (firmware version 20261028) |
| `intel-npu-driver` | 1.32.0 |
| `intel-compute-runtime` | 26.44.40734.11 (for the integrated GPU) |
| OpenVINO | 2026.5.1, from pip |

## Clock after boot

On the first driver load after boot, the NPU starts at 733 MHz while busy and reaches
1600 MHz, the maximum, within about 3 seconds. It does not stay at 733 MHz, so the
driver does not need to be loaded again. (An Alienware 18 Area-51 with the same NPU stays
at 733 MHz until then.)

## Driver tests

Intel's `npu-kmd-test` and a subset of `npu-umd-test` (from `intel-npu-driver-test`), run
on battery in Balanced mode and on AC in Performance mode, with the same result:

| | Result |
|---|---|
| `npu-kmd-test` | 91 passed, 5 skipped |
| `npu-umd-test` | 131 passed, 27 skipped, 4 failed |
| NPU clock while busy | 1600 MHz after the first seconds, in both modes |

The four failures are `CommandMemoryFill.FillMemoryWithPattern/1` and `/2`, and
`CommandMemoryFill.FillMemoryWithPatternUseEventSync/1` and `/2`. They fail on other
computers with the same NPU as well. Inference is not affected.

## Inference

A small CNN (12 convolution layers, input 224×224, random weights, ONNX) run with
OpenVINO's `benchmark_app` (throughput mode) for 20 s on each device, 3 runs per power
condition, with the screen off and the NVIDIA GPU asleep. Power is the CPU package power
(RAPL), which includes the integrated GPU and the NPU; idle is the package power with
nothing running. Ranges are over the 3 runs.

| | Battery, Balanced | Battery, Performance | AC, Balanced | AC, Performance |
|---|---|---|---|---|
| Idle | 2.5–2.6 W | 4.6–4.8 W | 2.9–3.2 W | 4.7–5.1 W |
| CPU | 182–183 FPS, 79 W | 181–182 FPS, 80 W | 197–202 FPS, 107–116 W | 193–197 FPS, 106–111 W |
| Integrated GPU | 342–343 FPS, 18–19 W | 346 FPS, 30–31 W | 347 FPS, 21 W | 348–349 FPS, 30 W |
| NPU | 515–516 FPS, 15 W | 525–526 FPS, 20–21 W | 518–519 FPS, 15–16 W | 527 FPS, 21 W |

- The NPU runs at 1600 MHz in every condition. It is about 50% faster than the integrated
  GPU, at lower power: in Balanced mode about 35 FPS per watt (about 43 counting only the
  power above idle), against about 18 (about 21) for the integrated GPU. Other models may
  give other results.
- Performance mode makes the NPU and the integrated GPU only 1–2% faster, for about 6 W
  and 11 W more on battery.
- On battery the CPU package stays at about 80 W; on AC it reaches about 110 W, and the CPU
  is about 8% faster. The integrated GPU and the NPU do not change with the power source.
- First compile with an empty cache: NPU 170–190 ms, or about 380 ms on battery in
  Balanced mode; integrated GPU 750–800 ms, or about 1.3 s on battery in Balanced mode.
  From the cache: NPU about 20–40 ms, integrated GPU about 200–390 ms.

## Measuring power with the NVIDIA GPU

Two things wake the NVIDIA GPU and add about 10 W to the battery power, and a few watts
to the CPU package power, while a benchmark runs:

- `nvidia-smi`. Called every second, it also keeps the GPU awake.
- OpenVINO's GPU device: it loads every OpenCL driver, NVIDIA's included. To load only
  Intel's, run it with `OCL_ICD_FILENAMES` set to the library named in
  `/etc/OpenCL/vendors/intel.icd` and `OCL_ICD_VENDORS=/nonexistent`.

To see whether the NVIDIA GPU is awake without waking it, read
`/sys/bus/pci/devices/0000:30:00.0/power/runtime_status` (`suspended` or `active`).
