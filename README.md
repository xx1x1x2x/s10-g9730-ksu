# S10 Snapdragon (G9730) — KernelSU: робоча папка

## Що з'ясовано по файлах

| Файл | Що це |
|---|---|
| `D:\Apricity-8.5-Beta-v2.zip` | ROM **Exynos 9820** (beyond0/1/2/x, One UI 8.5 / Android 16, порт з S926B). Ядро `4.14.356-openela-DevandroidKRNL` з KernelSU. `vendor` — exynos (`libexynosdisplay`, `libexynoscamera3`, `libbauthserver`, TEE). |
| `D:\Samsung s10 snap\*` | Сток **G9730ZHU8HXE1** (beyond1qlte, Qualcomm, Android 12/One UI 4.1). PIT `BEYOND1QLTE_CHN_HK`. |
| `D:\SM-G973U_...` | Сток US AT&T (Qualcomm), BL заблокований — не використовуємо. |
| `D:\odin_ready\boot_stock.img` | Стокове ядро G9730, `4.14.190-23725627-abG9730ZHU8HXE1`. |
| `D:\odin_ready\vbmeta.img`, `D:\vbmeta_disabled.tar` | vbmeta з вимкненою верифікацією. |
| `D:\twrp_3.7.1_g9730_fixed.tar` | TWRP під G9730 (vbmeta + recovery). |
| `SM-G973U_NA_12_Opensource.zip` (Samsung OSS) | Офіційні джерела ядра msm-4.14, Android 12 — база для збірки. |

## Чому Apricity "як є" на Snapdragon не поїде

1. Ядро + DTB Exynos 9820 не запускаються на msm (інший SoC/драйвери).
2. `vendor.img` ROM-у — exynos-специфічні HAL-и.
3. `updater-script` пише в `/dev/block/platform/13d60000.ufs/...` (exynos-шлях).

Тому: **окремо** (A) KernelSU-ядро для G9730, **окремо** (B) власна прошивка на базі G9730.

## Формат стокового boot.img (перевірено)

```
0x0000  ANDROID! v1, page=4096, ramdisk=0, cmdline=qcom...
0x1000  "UNCOMPRESSED_IMG" (16B)
0x1010  u32 = довжина Image
0x1014  Image (несжатий arm64, 47 120 400 Б)
   ...  DTB1 (500 223) + DTB2 (497 945) + DTB3 (173)
```

Тому `scripts/repack_boot.py` міняє лише Image і довжину, DTB лишаються стокові.

## План A — KernelSU на стоковій G9730

1. Джерела: `SM-G973U_NA_12_Opensource.zip` (Samsung OSS) — той самий msm-4.14, що й G9730.
2. Конфіг: точний `.config` витягнуто зі стокового ядра (IKCONFIG) → `g9730_defconfig.txt`.
3. Увімкнути `CONFIG_KSU=y` (KernelSU-Next, non-GKI 4.14), `CONFIG_KPROBES=y`, вимкнути Samsung RKP/DEFEX/PROCA.
4. `make ARCH=arm64 ... Image` → `repack_boot.py` → `boot_ksu.img`.
5. Прошити: TWRP → Install Image → Boot, або Odin AP з `boot.img` + `vbmeta_disabled`.

## План B — своя прошивка на G9730

База G9730 (system/product/vendor/odm) + модифікації. Порт Apricity можливий лише якщо брати Snapdragon-базу S24+ (S9260/S926U), а не exynos-system.
