# NVIDIA

## Apps take 3 seconds to open

**Problem:** the NVIDIA GPU is normally powered off, because the Intel GPU drives the
internal display. GTK4 apps render with Vulkan, and listing the Vulkan devices wakes the
NVIDIA GPU, which takes about 3 seconds.

| GTK4 startup | Time |
|---|---|
| NVIDIA GPU asleep | 3.1–3.2 s |
| NVIDIA GPU already awake | about 0.2 s |
| NVIDIA Vulkan driver hidden | about 0.12 s, GPU stays asleep |

Only GTK4 was measured. Other apps that use Vulkan are probably affected too.

**Fix:** hide the NVIDIA Vulkan driver by default, then log out and back in.

```
mkdir -p ~/.config/environment.d
echo 'VK_LOADER_DRIVERS_DISABLE=*nvidia*' > ~/.config/environment.d/50-vulkan-igpu.conf
```

**Undo:** delete that file, then log out and back in.

CUDA does not use Vulkan and is not affected.

## Running an app on the NVIDIA GPU

With the fix in place, Vulkan apps use the Intel GPU unless told otherwise:

- **From GNOME:** right-click the app and choose to launch it with the discrete GPU.
- **From a terminal:** `switcherooctl launch --gpu 1 <command>`. Run `switcherooctl list`
  to check the number. Verified: Vulkan then sees only the NVIDIA GPU.
- **Steam, when started from a terminal or at login:** set this as the game's launch options.
  Not yet tested with a real game.

  ```
  __NV_PRIME_RENDER_OFFLOAD=1 __GLX_VENDOR_LIBRARY_NAME=nvidia VK_LOADER_DRIVERS_SELECT="*nvidia*" %command%
  ```

## Without the NVIDIA driver

Fedora's own open-source driver also works: `nouveau`, with OpenGL running on Vulkan
(Zink on NVK). Nothing needs to be installed. Tested on Fedora 45 Live (kernel 7.2.11,
Mesa 26.2.3):

- OpenGL 4.6 and Vulkan programs ran on the NVIDIA GPU, in a window and off-screen, with
  no errors in the kernel log.
- The GPU powered off when idle and woke up again, 3 out of 3 times.
- `vulkaninfo --summary` fails with `ERROR_OUT_OF_HOST_MEMORY` while it looks for
  displays. Vulkan programs are not affected.

Apps use the Intel GPU by default. To run one on the NVIDIA GPU:

```
DRI_PRIME=pci-0000_30_00_0 <program>
```

Not tested: external displays, long loads, video and games.

### Speed compared with NVIDIA's driver

NVIDIA's driver is clearly faster, except in the Vulkan window test. Measured with `clpeak`
(Vulkan), `glmark2` and `vkmark`, on AC power with the performance profile:

| Test | nouveau, Mesa 26.3.2 | NVIDIA 620.85.02 | NVIDIA is |
|---|---|---|---|
| OpenGL 3840x2160 off-screen, `terrain` | 802 FPS | 1335 FPS | 1.7 times as fast |
| OpenGL 3840x2160 off-screen, `refract` | 1569 FPS | 3935 FPS | 2.5 times as fast |
| Single precision | 33.1 TFLOPS | 57.9 TFLOPS | 1.7 times as fast |
| Half precision | 46.7 TFLOPS | 58.9 TFLOPS | 1.3 times as fast |
| Matrix, fp16 | 155 TFLOPS | 231 TFLOPS | 1.5 times as fast |
| Matrix, int8 | 313 TOPS | 463 TOPS | 1.5 times as fast |
| Double precision | 1.18 TFLOPS | 1.18 TFLOPS | the same |
| Memory bandwidth | 745 GB/s | 837 GB/s | 1.1 times as fast |
| Vulkan 1920x1080 window, `shading` | 2245 FPS | 1190 FPS | about half as fast |
| Vulkan 1920x1080 window, `desktop` | 2132 FPS | 1234 FPS | about 0.6 times as fast |

Why NVIDIA's driver is slower in the Vulkan window test is unknown.

These are short, single runs. The kernels were different too: 7.2.11 on Fedora Live with
nouveau, 7.3.9 on the installed system with NVIDIA's driver.

With the NVIDIA Vulkan driver hidden, as described above, a Vulkan benchmark tests the
Intel GPU. Choose the NVIDIA GPU, and check the device name in the output:

```
VK_LOADER_DRIVERS_SELECT="*nvidia*" clpeak --vulkan
VK_LOADER_DRIVERS_SELECT="*nvidia*" vkmark --winsys wayland --size 1920x1080 -p mailbox -b shading:shading=phong -b desktop
__NV_PRIME_RENDER_OFFLOAD=1 glmark2-es2-wayland --off-screen --size 3840x2160 -b terrain -b refract
```

## Driver updates

The driver is `akmod-nvidia` from [RPM Fusion](https://rpmfusion.org/Howto/NVIDIA),
which builds the module for each kernel. After updating the kernel or the driver, check
that the module is ready **before** rebooting:

```
sudo akmods --kernels <new kernel version>
modinfo -k <new kernel version> -F version nvidia
```

The second command must print the driver version.

## CUDA on Fedora 45

- Fedora 45 ships GCC 16. CUDA 13.2 does not support it, and compiling failed even with
  `-allow-unsupported-compiler`. CUDA 13.5 works: C++17 and C++20 code compiled and ran
  on the GPU.
- On 2026-12-19, NVIDIA's `fedora45` repository did not have `cuda-toolkit` yet. The
  `fedora44` repository works.
- NVIDIA's repository also contains driver packages, which can conflict with the ones
  from RPM Fusion. Exclude them, using the repository ID from your `.repo` file:

  ```
  sudo dnf config-manager setopt '<repo-id>.excludepkgs=nvidia-driver*,nvidia-settings,nvidia-modprobe,nvidia-persistenced,nvidia-xconfig'
  ```

  The exclusion is tied to the repository ID. If you rename the repository, set it again.
