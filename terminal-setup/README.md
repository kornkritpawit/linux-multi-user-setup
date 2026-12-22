# Terminal setup: Oh My Posh + ble.sh (bash)

ตั้ง prompt และตัวเดาคำสั่งของ bash ให้เหมือนกันทุกเครื่อง แต่ละคนลงใน home ของตัวเอง

| ส่วน | หน้าที่ | เวอร์ชันที่ทดสอบ |
|---|---|---|
| [Oh My Posh](https://ohmyposh.dev) | วาด prompt | v31.8.0 |
| [ble.sh](https://github.com/akinomyoga/ble.sh) | เดาคำสั่งจาก history แบบ PSReadLine | 0.4.0-devel4 (`d81fd54f`) |
| Meslo Nerd Font | ไอคอนใน prompt | จาก `oh-my-posh font install` |
| `paradox.omp.json` | ธีม paradox ที่ปรับเอง | อยู่ในโฟลเดอร์นี้ |

## ติดตั้งบน Linux

ไม่ต้องใช้ root ยกเว้นข้อ 1 รันคำสั่งจากโฟลเดอร์นี้

### 1. แพ็กเกจที่ต้องมี

```bash
# Rocky / RHEL / Fedora
sudo dnf install -y curl unzip git make gawk fontconfig

# Debian / Ubuntu
sudo apt install -y curl unzip git make gawk fontconfig
```

### 2. Oh My Posh และ config

```bash
mkdir -p ~/.local/bin ~/.config/oh-my-posh
curl -fsSL https://ohmyposh.dev/install.sh | bash -s -- -d ~/.local/bin -v v31.8.0
cp paradox.omp.json ~/.config/oh-my-posh/
```

ตัด `-v v31.8.0` ออกถ้าต้องการรุ่นล่าสุด เลขเวอร์ชันต้องมี `v` นำหน้า ไม่งั้นได้ 404

### 3. ble.sh

```bash
git clone --recursive --depth 1 --shallow-submodules https://github.com/akinomyoga/ble.sh.git ~/ble.sh
make -C ~/ble.sh install PREFIX=~/.local
```

จะได้รุ่นล่าสุดของ ble.sh ซึ่งอาจใหม่กว่ารุ่นที่ทดสอบ อัปเดตภายหลังด้วย `ble-update`

### 4. แก้ `~/.bashrc`

ลำดับสำคัญ: โหลด ble.sh **บนสุด** และ attach **ล่างสุด**

ใส่บนสุดของไฟล์:

```bash
# ble.sh: load first, attach at the end of this file
if [[ $- == *i* && -r "$HOME/.local/share/blesh/ble.sh" ]]; then
    source "$HOME/.local/share/blesh/ble.sh" --noattach
fi
```

ใส่ล่างสุดของไฟล์:

```bash
export PATH="$HOME/.local/bin:$PATH"

# Oh My Posh prompt
[[ $- == *i* ]] && eval "$(oh-my-posh init bash --config "$HOME/.config/oh-my-posh/paradox.omp.json")"

# PSReadLine-style prediction
if [[ ${BLE_VERSION-} ]]; then
    bleopt complete_auto_complete=1    # ghost text from history
    bleopt complete_auto_menu=         # no automatic candidate list; press Tab (set e.g. 800 ms to enable)
    bleopt exec_errexit_mark=          # hide "[ble: exit N]"; the prompt already shows a red icon
    bleopt highlight_syntax= highlight_filename= highlight_variable=   # no command coloring: faster typing (delete this line to restore)
fi

HISTSIZE=10000
HISTFILESIZE=20000

# Keep this last
[[ ${BLE_VERSION-} ]] && ble-attach
```

จากนั้นรัน `exec bash`

ค่า ble.sh ชุดนี้เลือกให้พิมพ์ลื่นที่สุดโดยยังมีตัวเดาจาก history (ตัวเลขวัดจากเครื่องหนึ่ง ใช้เทียบกันเท่านั้น):

| แบบ | หน่วงต่อปุ่ม (ค่ากลาง) |
|---|---|
| เปิดสีคำสั่ง | ~61 ms |
| **ปิดสีคำสั่ง (ที่ใช้อยู่)** | **~40 ms** |
| bash เปล่า ไม่มี ble.sh | ~0.2 ms |

### 5. ฟอนต์

**ลงฟอนต์บนเครื่องที่เปิดหน้าต่าง terminal** ถ้าใช้ผ่าน SSH ให้ลงที่เครื่องต้นทาง ไม่ใช่ที่ server

```bash
oh-my-posh font install meslo
```

แล้วเลือก `MesloLGM Nerd Font` ใน settings ของ terminal (VS Code: `terminal.integrated.fontFamily`)

### 6. เช็กผล

```bash
oh-my-posh version
oh-my-posh print primary --config ~/.config/oh-my-posh/paradox.omp.json --shell bash --plain
echo "$BLE_VERSION"      # ต้องไม่ว่าง
```

## ติดตั้งบน Windows (PowerShell)

ส่วนนี้ยังไม่ได้ทดสอบ

```powershell
winget install JanDeDobbeleer.OhMyPosh --source winget
oh-my-posh font install meslo
```

วาง `paradox.omp.json` ไว้ข้าง `$PROFILE` แล้วเพิ่มใน `$PROFILE`:

```powershell
oh-my-posh init pwsh --config "$(Split-Path $PROFILE)\paradox.omp.json" | Invoke-Expression
Set-PSReadLineOption -PredictionSource History
Set-PSReadLineOption -PredictionViewStyle ListView
```

## Prompt ปัจจุบันแสดงอะไรบ้าง

บรรทัดแรกเรียงจากซ้าย บรรทัดที่สองมีแค่ `❯`

| Segment | แสดงเมื่อ | แสดงอะไร |
|---|---|---|
| `root` | เป็น root | สายฟ้า |
| `session` | ตลอด | `user@host` |
| `path` | ตลอด | path เต็ม คั่นด้วยไอคอน |
| `git` | อยู่ใน git repo | ชื่อ branch |
| `python` | อยู่ในโฟลเดอร์ Python หรือมี venv | ชื่อ venv (ตั้งใจไม่แสดงเวอร์ชัน) |
| `status` | คำสั่งก่อนหน้า error | ไอคอนพื้นแดง |

## Setting ที่ปรับได้

แก้ใน `paradox.omp.json` ทุกตัวในตารางมีใน v31.8.0
ส่วนใหญ่ยังไม่ได้เปิดใช้ ดูทั้งหมดที่ [เอกสาร](https://ohmyposh.dev/docs/configuration/general)

### ระดับไฟล์

| Setting | ทำอะไร |
|---|---|
| `transient_prompt` | ย่อ prompt เก่าให้เหลือสั้นๆ (bash ต้องมี ble.sh) |
| `secondary_prompt` | prompt ตอนพิมพ์คำสั่งหลายบรรทัด |
| `console_title_template` | ชื่อหน้าต่างหรือแท็บ เช่น `{{ .Folder }}` |
| `palette` / `palettes` | ตั้งชื่อสีไว้ใช้ซ้ำ / สลับชุดสี |
| `var` | ตัวแปรสำหรับใช้ใน template |
| `extends` | ต่อยอดจาก config อื่น |
| `upgrade` | `notice` แจ้งรุ่นใหม่, `auto` อัปเดตเอง, `interval` ความถี่ (ตอนนี้ปิดทั้ง `notice` และ `auto`) |
| `shell_integration` | ให้ terminal รู้ขอบเขตของแต่ละคำสั่ง |
| `enable_cursor_positioning` | ซ่อนบรรทัดว่างด้านบนเมื่ออยู่บนสุดของจอ |
| `cursor_style` | รูปเคอร์เซอร์ เช่น `blinking_bar` |
| `final_space` | เว้นวรรคท้าย prompt |
| `tooltips` | แสดงข้อมูลตามคำสั่งที่กำลังพิมพ์ (**ใช้กับ bash ไม่ได้**) |

### ระดับ block

| Setting | ทำอะไร |
|---|---|
| `type` | `prompt` หรือ `rprompt` (ชิดขวา, bash ต้องมี ble.sh) |
| `alignment`, `newline` | ซ้าย/ขวา, ขึ้นบรรทัดใหม่ |
| `filler`, `overflow` | ตัวอักษรเติมช่องว่าง, ทำอย่างไรเมื่อที่ไม่พอ |

### ระดับ segment

| Setting | ทำอะไร |
|---|---|
| `type`, `template` | ชนิดข้อมูล และข้อความที่แสดง |
| `style` | `powerline`, `plain`, `diamond`, `accordion` |
| `foreground`, `background` | สี (เติม `_templates` เพื่อเปลี่ยนสีตามเงื่อนไข) |
| `options` | ตัวเลือกเฉพาะ segment (config นี้ใช้ชื่อเดิม `properties` ซึ่งยังใช้ได้) |
| `include_folders`, `exclude_folders` | แสดงหรือซ่อนตามโฟลเดอร์ |
| `min_width`, `max_width` | ซ่อนตามความกว้างจอ |
| `cache`, `timeout` | ลดเวลารอ segment ที่ช้า |

### ตัวอย่าง: เปิด transient prompt และแจ้งรุ่นใหม่

เพิ่มไว้ก่อน `"blocks"`:

```json
"transient_prompt": {
  "template": "❯ ",
  "foreground": "#007ACC",
  "background": "transparent"
},
"upgrade": { "source": "cdn", "notice": true, "auto": false, "interval": "168h" },
```

## คำสั่งที่ใช้บ่อย

| คำสั่ง | ทำอะไร |
|---|---|
| `oh-my-posh enable reload` | แก้ config แล้วเห็นผลทันที (ปิดด้วย `disable reload`) |
| `oh-my-posh toggle git` | ซ่อน/แสดง segment ชั่วคราว |
| `oh-my-posh debug` | ดูว่า segment ไหนช้าหรือไม่แสดง |
| `oh-my-posh config export` | ดู config ที่ใช้จริงรวมค่า default |
| `oh-my-posh upgrade` | อัปเดตเป็นรุ่นล่าสุด |
| `oh-my-posh cache clear` | ล้าง cache |

ธีมสำเร็จรูปอยู่ที่ `~/.cache/oh-my-posh/themes`

## แก้ปัญหา

- **ไอคอนเป็นสี่เหลี่ยม**: terminal ยังไม่ได้เลือก Nerd Font (ข้อ 5)
- **แก้ config แล้วไม่เปลี่ยน**: config ถูก cache ไว้ เปิด shell ใหม่ หรือใช้ `enable reload`
- **`oh-my-posh: command not found`**: บรรทัด `PATH` ต้องอยู่ก่อนบรรทัด `oh-my-posh init`
- **ไม่มีข้อความเดาคำสั่ง**: ดูว่า `$BLE_VERSION` ว่างไหม และ `ble-attach` อยู่ท้ายไฟล์หรือไม่
- **ทดสอบด้วย `bash -ic '...'` แล้ว ble.sh ไม่โหลด**: เป็นปกติ ให้เปิด terminal จริง