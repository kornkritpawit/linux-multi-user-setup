# เครื่องมือสำหรับนักพัฒนา

ข้อ 1 ผู้ดูแลทำครั้งเดียวต่อเครื่อง ที่เหลือผู้ใช้แต่ละคนรันในบัญชีของตัวเอง **ไม่ต้องใช้ sudo** ทุกอย่างลงใน home จึงไม่ชนกับเวอร์ชันของคนอื่น เลือกเฉพาะตัวที่ใช้ได้ ยกเว้น Python ที่ต้องลง uv ก่อน

| เครื่องมือ | ลงที่ | อัปเดต |
|---|---|---|
| Claude Code | `~/.local/bin/claude` | อัปเดตเอง |
| Antigravity CLI | `~/.local/bin/agy` | อัปเดตเอง |
| nvm + Node.js | `~/.nvm` | `nvm install --lts` |
| uv + Python | `~/.local/bin`, `~/.local/share/uv` | `uv self update`, `uv python upgrade` |
| pyenv (ถ้าต้องใช้) | `~/.pyenv` | `pyenv update` |
| .NET SDK | `~/.dotnet` | รันคำสั่งติดตั้งซ้ำ |
| Rust | `~/.cargo`, `~/.rustup` | `rustup update` |
| Android CLI + SDK | `~/.local/bin/android`, `~/Android/Sdk` | `android update`, `android sdk update` |
| gh, glab | `~/.local/bin` | รันคำสั่งติดตั้งซ้ำ |
| fallow, pnpm | ใน Node.js ของ nvm | `npm install -g` ซ้ำ |

## 1. แพ็กเกจของระบบ (ผู้ดูแล)

```bash
# Debian / Ubuntu
sudo apt update
sudo apt install -y git curl unzip tar xz-utils jq build-essential pkg-config libssl-dev libicu-dev
```

```bash
# RHEL / Rocky / Alma
sudo dnf install -y git curl unzip tar xz jq gcc gcc-c++ make pkgconf openssl-devel libicu libatomic
```

Rust ต้องใช้ `gcc` ตอน link, .NET ต้องใช้ `libicu` และ Node.js บน RHEL ต้องใช้ `libatomic`

## 2. AI coding CLI

```bash
curl -fsSL https://claude.ai/install.sh | bash
```

```bash
curl -fsSL https://antigravity.google/cli/install.sh | bash
```

เปิด shell ใหม่ แล้วรัน `claude` หรือ `agy` เพื่อ login ด้วยบัญชีของตัวเอง

## 3. nvm และ Node.js

```bash
curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.42.0/install.sh | bash
export NVM_DIR="$HOME/.nvm"
. "$NVM_DIR/nvm.sh"
nvm install --lts
```

- ดูรุ่นใหม่ของ nvm ที่ [หน้า release](https://github.com/nvm-sh/nvm/releases)
- `npm install -g` ลงแยกตามเวอร์ชันของ Node เมื่อเปลี่ยนเวอร์ชันให้ใช้ `nvm install --lts --reinstall-packages-from=current`
- ห้ามใช้ `sudo npm install -g`

## 4. uv และ Python

```bash
curl -LsSf https://astral.sh/uv/install.sh | sh
export PATH="$HOME/.local/bin:$PATH"
uv python install
```

ใช้ Python ผ่าน uv ในแต่ละโปรเจกต์ ไม่ต้องแตะ `python3` ของระบบ

```text
uv init my-app && cd my-app
uv add requests
uv run main.py
uvx ruff check .          # รันเครื่องมือโดยไม่ต้องติดตั้ง
```

### pyenv (เฉพาะโปรเจกต์ที่ใช้อยู่แล้ว)

uv จัดการเวอร์ชัน Python ได้อยู่แล้วและไม่ต้อง compile โปรเจกต์ใหม่จึงใช้ uv ตัวเดียวพอ ถ้าต้องใช้ pyenv ให้ผู้ดูแลลง library สำหรับ build ก่อน

```bash
# Debian / Ubuntu
sudo apt install -y zlib1g-dev libbz2-dev libreadline-dev libsqlite3-dev libncursesw5-dev tk-dev libffi-dev liblzma-dev libzstd-dev
```

```bash
# RHEL / Rocky / Alma
sudo dnf install -y patch zlib-devel bzip2-devel readline-devel sqlite-devel tk-devel libffi-devel xz-devel
```

จากนั้นผู้ใช้รันเอง

```bash
curl -fsSL https://pyenv.run | bash
~/.pyenv/bin/pyenv init --install bash
```

เปิด shell ใหม่ แล้วลงเวอร์ชันที่โปรเจกต์ต้องใช้

```text
MAKE_OPTS=-j8 pyenv install 3.13     # ไม่ใส่จะ compile ด้วยทุก core ของเครื่อง
cd my-project && pyenv local 3.13
```

เมื่อลงทั้งคู่ คำสั่ง `python` จะเป็นของ pyenv ส่วน `uv run` ยังเลือก Python ตามโปรเจกต์

## 5. .NET SDK

```bash
curl -fsSL https://dot.net/v1/dotnet-install.sh | bash -s -- --channel LTS
cat >> ~/.bashrc <<'RC'

# .NET
export DOTNET_ROOT="$HOME/.dotnet"
export PATH="$DOTNET_ROOT:$DOTNET_ROOT/tools:$PATH"
RC
```

เพิ่มใน `~/.bashrc` ครั้งเดียวพอ ถ้าต้องการรุ่นอื่นลงคู่กันได้ เช่น `--channel 10.0`

## 6. Rust

```bash
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
~/.cargo/bin/rustup component add clippy rustfmt
```

- ใช้ `--profile minimal` เพราะแบบปกติใช้ราว 1.3 GB ต่อคน และเกินครึ่งเป็นเอกสาร offline
- ที่โตเร็วคือโฟลเดอร์ `target/` ของแต่ละโปรเจกต์ ล้างได้ด้วย `cargo clean`

## 7. GitHub CLI และ GitLab CLI

```bash
ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/')
latest() { curl -fsSL -o /dev/null -w '%{url_effective}' "$1" | sed 's|.*/v||'; }
mkdir -p ~/.local/bin

V=$(latest https://github.com/cli/cli/releases/latest)
curl -fsSL "https://github.com/cli/cli/releases/download/v$V/gh_${V}_linux_$ARCH.tar.gz" |
  tar -xz -C ~/.local --strip-components=1 "gh_${V}_linux_$ARCH/bin/gh"

V=$(latest https://gitlab.com/gitlab-org/cli/-/releases/permalink/latest)
curl -fsSL "https://gitlab.com/gitlab-org/cli/-/releases/v$V/downloads/glab_${V}_linux_$ARCH.tar.gz" |
  tar -xz -C ~/.local bin/glab
```

แต่ละคน login ด้วยบัญชีของตัวเอง

```text
gh auth login
glab auth login                              # gitlab.com
glab auth login --hostname gitlab.example.com   # GitLab ขององค์กร
```

## 8. เครื่องมือที่ใช้ Node.js

ลงหลังข้อ 3

```bash
npm install -g pnpm fallow
```

- **fallow** ตรวจโค้ด JavaScript / TypeScript เช่นโค้ดที่ไม่ได้ใช้และโค้ดซ้ำ รัน `fallow` ในโปรเจกต์
- **Context7** ให้ AI coding CLI ดึงเอกสาร library รุ่นปัจจุบัน ต้องใช้ Node.js 22 ขึ้นไป รันใน terminal แล้วเลือกตามที่ถาม

  ```text
  npx ctx7@latest setup
  ```

  คำสั่งนี้แก้ config ของ AI CLI ใน home ของเรา ถอนได้ด้วย `npx ctx7@latest remove`

### ปลั๊กอินของ Claude Code

ชุด skill สำหรับงานพัฒนา เช่น TDD, code review และเขียน PR จาก [utarn/engineer-skills](https://github.com/utarn/engineer-skills)

```bash
claude plugin marketplace add utarn/engineer-skills
claude plugin install utarn-skills@utarn
```

Bright Data สำหรับค้นและดึงข้อมูลจากเว็บ ต้องมีบัญชี Bright Data ของตัวเอง

```bash
npm install -g @brightdata/cli
claude plugin marketplace add brightdata/skills
claude plugin install brightdata-plugin@brightdata-plugins
```

login ผ่าน SSH ที่ไม่มีเบราว์เซอร์ด้วย `bdata login --device`

ปลั๊กอินทำงานด้วยสิทธิ์ของบัญชีเรา ลงเฉพาะแหล่งที่เชื่อถือ และเฉพาะตัวที่ใช้

## 9. Android

ใช้ Android CLI กับ SDK ที่ `~/Android/Sdk` สร้างและ build แอปจาก terminal ได้ครบ รองรับเฉพาะ Linux x86_64

ผู้ดูแลลง JDK สำหรับ build ด้วย Gradle

```bash
# Debian / Ubuntu
sudo apt install -y openjdk-21-jdk-headless
```

```bash
# RHEL / Rocky / Alma
sudo dnf install -y java-21-openjdk-devel
```

จากนั้นผู้ใช้รันเอง เลือก platform ให้ตรงกับ `compileSdk` ของโปรเจกต์ ตั้งแต่ API 37 ชื่อแพ็กเกจมีเลขย่อยด้วย เช่น `android-37.0` ส่วนรุ่นก่อนหน้าเป็น `android-36`

```bash
curl -fsSL https://dl.google.com/android/cli/latest/linux_x86_64/install.sh | bash
export PATH="$HOME/.local/bin:$PATH"
android sdk install platform-tools platforms/android-37.0 build-tools/36.0.0
cat >> ~/.bashrc <<'RC'

# Android
export ANDROID_HOME="$HOME/Android/Sdk"
export PATH="$PATH:$ANDROID_HOME/platform-tools"
RC
```

- การติดตั้ง SDK ถือว่ายอมรับ [ข้อตกลงของ Android SDK](https://developer.android.com/studio/terms)
- Android CLI ส่งข้อมูลการใช้งานให้ Google ปิดได้ด้วย `--no-metrics`
- `sdkmanager` เลิกแนะนำให้ใช้แล้ว ให้ใช้ `android sdk` แทน

สร้างและ build โปรเจกต์ทดลอง

```text
android create empty-activity --name=Demo --output=demo
cd demo && ./gradlew assembleDebug
```

ถ้าขึ้น `Failed to find target with hash string` แปลว่ายังไม่ได้ลง platform ที่โปรเจกต์ใช้ ให้ลงด้วย `android sdk install` ก่อน build

ต่อมือถือจริงหรือ emulator ดูที่ [คู่มือ Android ของ Orca](../orca/docs/android-devices.md)

## 10. ตัวเลือกเพิ่มเติม

Bun

```bash
curl -fsSL https://bun.com/install | bash
```

Go

```bash
GO=$(curl -fsSL 'https://go.dev/VERSION?m=text' | head -1)
ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/')
mkdir -p ~/.local && rm -rf ~/.local/go
curl -fsSL "https://go.dev/dl/$GO.linux-$ARCH.tar.gz" | tar -xz -C ~/.local
grep -q '.local/go/bin' ~/.bashrc ||
  echo 'export PATH="$HOME/.local/go/bin:$HOME/go/bin:$PATH"' >> ~/.bashrc
```

## ตรวจผล

เปิด shell ใหม่ แล้วรัน ตัวที่ไม่ได้ลงจะขึ้น `-`

```bash
for c in claude agy node npm uv pyenv dotnet rustc cargo gh glab pnpm fallow android adb bun go; do
  case $c in go) v=version ;; *) v=--version ;; esac
  printf '%-8s %s\n' "$c" "$(command -v "$c" >/dev/null && "$c" $v 2>/dev/null | head -1 || echo -)"
done
command -v uv >/dev/null && uv python list --only-installed
```

## ข้อควรรู้

- คำสั่ง `curl ... | bash` รันโค้ดจากเว็บนั้นทันทีด้วยสิทธิ์ของเรา ใช้เฉพาะ URL ทางการ และห้ามใส่ `sudo` ข้างหน้า `bash`
- อย่าลงเครื่องมือหรือ login ไว้ใน `/workspace` เพราะสมาชิกคนอื่นแก้ไฟล์ที่เรารันได้
- ตัวติดตั้งหลายตัวเติมบรรทัดท้าย `~/.bashrc` ถ้าใช้ ble.sh ตาม [terminal-setup](../terminal-setup/README.md) ให้ย้ายบรรทัด `ble-attach` กลับไปล่างสุด
- ถ้าขึ้น `command not found` ให้เปิด shell ใหม่ก่อน ถ้ายังไม่ได้ ตรวจว่า `~/.bashrc` มี `~/.local/bin` ใน `PATH`
- โปรแกรมที่ systemd หรือ cron เรียกจะไม่อ่าน `~/.bashrc` ให้ใช้ path เต็ม
