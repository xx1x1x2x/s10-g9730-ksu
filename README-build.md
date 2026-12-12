# S10 Snapdragon (SM-G9730) — KernelSU, збірка через GitHub Actions

## Статус файлів

| Що | Де |
|---|---|
| Стокове ядро G9730 (`4.14.190-23725627-abG9730ZHU8HXE1`) | `stock/boot_stock.img` |
| Точний `.config` зі стокового ядра (витягнуто з IKCONFIG) | `config/g9730_defconfig` |
| Формат boot.img + перепакування | `scripts/repack_boot.py` |
| Завантаження джерел Samsung (msm-4.14, Android 12) | `scripts/get_source.sh` |
| Збірка + інтеграція KernelSU | `scripts/build.sh` |
| CI | `.github/workflows/build.yml` |

## Як це працює

1. `stock/boot_stock.img` — `ANDROID!` v1, page 4096, ramdisk 0.
   Ядро: `"UNCOMPRESSED_IMG"` + `u32 len` + ARM64 `Image` + DTB1+DTB2+DTB3.
2. Workflow збирає новий `Image` з джерел Samsung і підміняє **тільки його**,
   DTB лишаються стокові (вони під це залізо).
3. `LOCALVERSION` навмисно = `-23725627-abG9730ZHU8HXE1`, щоб vermagic
   збігався зі стоковими модулями (у vendor їх лише 3: `rmnet_perf.ko`,
   `rmnet_shs.ko`, `rdbg.ko` — не критичні для завантаження).
4. `CONFIG_MODULE_SIG_FORCE` вимкнено, `CONFIG_MODVERSIONS` лишається.

## Кроки (один раз)

1. Створити **порожній публічний** репозиторій на GitHub, наприклад `s10-g9730-ksu`.
2. У папці `D:\S10-KSU`:

```powershell
git init
git add .
git commit -m "G9730 KernelSU build"
git branch -M main
git remote add origin https://github.com/<ВАШ_ЛОГІН>/s10-g9730-ksu.git
git push -u origin main
```

3. На GitHub: **Actions → build-g9730-ksu → Run workflow**
   - `flavor`: спочатку `minimal`
   - решта — як є.
4. Дочекатись збірки, завантажити артефакт `boot_ksu.img`.

Якщо Samsung не дасть завантажити джерела з раннера (Cloudflare):
5. Взяти `SM-G973U_NA_12_Opensource.zip` (233 МБ, вже є в `source/`),
   залити його в **Releases** репозиторію як ассет `src`.
6. Запустити workflow, вказавши `source_zip_url` =
   `https://github.com/<ВАШ_ЛОГІН>/s10-g9730-ksu/releases/download/src/SM-G973U_NA_12_Opensource.zip`

## Прошивка

Через TWRP (найпростіше):
1. `boot_ksu.img` → на телефон.
2. TWRP → Install → Install Image → вибрати `boot_ksu.img` → **Boot**.
3. Reboot. Поставити KernelSU Manager (v0.9.5).

Через Odin: `out/boot_ksu.tar` у слот **AP**, `vbmeta_disabled.tar` — якщо ще не прошитий.

## Якщо не завантажується (bootloop)

- Повернути `stock/boot_stock.img` через TWRP (Install Image → Boot) — телефон оживе.
- Спробувати `flavor=noknox` (вимикає DEFEX/PROCA/RKP).
- Перевірити `out/build.log` і лог `dmesg` через TWRP.

## Важливо

Це **не** запускає Apricity (Exynos/One UI 8.5) на Snapdragon. Це KernelSU на
стоковій G9730. Порт самого ROM — окремий проєкт (див. README нижче).
