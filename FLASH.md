# Прошивка boot_ksu.img (G9730, TWRP)

## 0. Бекап (обов'язково, 1 хв)
У TWRP: **Backup → Boot** (зберегти на SD/USB). Це ваш відкат.

## 1. Залити файл
`boot_ksu.img` → у пам'ять телефону (Download/boot_ksu.img).

## 2. Прошити
TWRP → **Install** → **Install Image** → вибрати `boot_ksu.img` → **Boot** → Swipe to confirm.

НЕ "Recovery", НЕ "System Image" — саме **Boot**.

## 3. Перезавантажити
Reboot → System. Перший запуск може бути довшим (2–5 хв).

## 4. Поставити менеджер
KernelSU Manager **v0.9.5** (не новіший — ядро на KSU v0.9.5):
https://github.com/tiann/KernelSU/releases/tag/v0.9.5
Відкрити → має показати "Working" і версію ядра
`4.14.190-23725627-abG9730ZHU8HXE1`.

## Якщо бутлуп
1. TWRP (Vol+ + Bixby + Power) → **Restore** ваш Backup Boot, або
2. TWRP → Install Image → `stock/boot_stock.img` → Boot, або
3. Odin: `D:\odin_ready\boot_stock.img` в AP (попередньо загорнути в tar).

## Якщо завантажилось, але root не працює
- Перевірити: `adb shell su -v` / менеджер показує "Not installed".
- Тоді зібрати `flavor=noknox` (уже зібраний варіант) або перевірити dmesg:
  `adb shell dmesg | grep -i -E "kernelsu|ksu"`.

## Що саме змінено в образі
- Тільки ARM64 `Image` всередині `ANDROID!`-заголовка.
- DTB1/DTB2/DTB3, `SEANDROIDENFORCE`, вбудована vbmeta і AVB-футер — **стокові, на своїх місцях**.
- `kernel_size` оновлено; решта байтів ідентична стоку (перевірено самотестом).
