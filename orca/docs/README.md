# ใช้งานชุดเดียวกันบนคอมพิวเตอร์และ Orca Mobile

เมื่อผู้ใช้ต้องการทำงานที่เปิดผ่าน SSH ต่อบนมือถือ ให้ทั้งสองเครื่องเชื่อม **SSH runtime เดียวกันของบัญชี Linux เดียวกันบน server เดียวกัน** วิธีนี้ใช้ข้อมูลชุดเดียวใน `~/.orca` โดยไม่มีการคัดลอกไฟล์หรือรวมประวัติจาก `~/.config/orca` หน้าตาและฟีเจอร์ที่แสดงอาจต่างกันตามแอป

```text
Desktop Orca → SSH target ────────────────────┐
                                             ↓
Orca Mobile → WireGuard → VPN_IP:P → 127.0.0.1:P → ~/.orca
```

## กติกา

- เปิด proxy แยกตามบัญชีด้วย systemd user service และ bind เฉพาะ IPv4 ของ VPN จำกัด firewall ให้เฉพาะอุปกรณ์ VPN ที่ได้รับอนุญาต
- ใช้พอร์ต P จาก WebSocket ของ SSH runtime ปัจจุบันทั้งฝั่ง VPN และ loopback ตัว proxy อ่านค่าใหม่เองเมื่อ runtime เปลี่ยน เลขพอร์ตตาม UID ในสคริปต์ใช้สำหรับ standalone เท่านั้น
- ตรวจทุกบัญชีที่ใช้ VPN IP เดียวกันก่อนจองพอร์ต หาก standalone หรือ proxy อื่นใช้ VPN_IP:P อยู่ ให้จัดสรรพอร์ตที่ว่างให้บริการที่ย้ายได้ก่อน ห้ามหยุดบริการของบัญชีอื่นเอง
- ออก QR จากบัญชีเจ้าของ SSH โดยตรง เก็บ QR, pairing link และไฟล์ `orca-runtime.json` เป็นความลับ ห้ามใส่ในคู่มือหรือ log
- หลัง reboot ให้เปิด SSH target จากคอมพิวเตอร์อีกครั้งเพื่อเริ่ม runtime แม้ proxy จะเริ่มอัตโนมัติแล้วก็ตาม

## ติดตั้ง

ตัวอย่างสำหรับ Linux ที่มี systemd user manager, Python 3, WireGuard และเครื่องมือใน [README หลัก](../README.md) ทดสอบบน Ubuntu 24.04 x86_64 ให้คัดลอกโฟลเดอร์ `orca/` ไปเครื่องปลายทาง แล้วรันจากภายในโฟลเดอร์นั้น

### 1. ตรวจ IP และพอร์ต

เปิดโปรเจกต์จากคอมพิวเตอร์ผ่าน SSH target ของบัญชีปลายทางก่อน รันในเทอร์มินัลของบัญชีนั้น

```bash
id -un
ip -br -4 addr
ss -ltn
python3 - <<'PY'
import json
from pathlib import Path
record = json.loads((Path.home() / ".orca/orca-runtime.json").read_text())
print(next(t["endpoint"] for t in record["transports"] if t["kind"] == "websocket"))
PY
```

ต้องเห็น `ws://127.0.0.1:P` และ listener ตรงกัน จด P ไว้ หากไม่มีไฟล์ให้ตรวจ SSH target และชื่อบัญชีก่อน

### 2. เตรียมคำสั่ง orca-server

[สคริปต์](../orca-server.sh) รุ่นนี้อ่าน `--pairing-address` จาก `~/.config/systemd/user/orca-serve.service` แม้เลือกใช้ SSH จึงต้องมีไฟล์ unit นี้และ binary ที่ `/opt/orca-server/current/bin/orca-ide` ถ้ามีอยู่แล้ว ให้ตรวจว่า IP ตรงและคำสั่งที่ติดตั้งรองรับ `orca-mobile-ssh.service` แล้วข้ามการ setup

```bash
grep -o -- '--pairing-address [^ ]*' ~/.config/systemd/user/orca-serve.service
grep -F orca-mobile-ssh.service /usr/local/bin/orca-server
```

สำหรับเครื่องใหม่ ให้ผู้ดูแลแก้สามค่าตัวอย่างก่อนรัน เลือกพอร์ต standalone ที่ว่างและแยกจาก P คำสั่งนี้เปิด linger และเริ่ม standalone ด้วย หากมี wrapper เดิมให้ตรวจความต่างก่อนแทนที่เพราะใช้ร่วมกันทุกบัญชี

```bash
ACCOUNT=alice
VPN_IP=10.0.0.10
STANDALONE_PORT=7801
sudo install -m 755 orca-server.sh /usr/local/bin/orca-server
sudo orca-server setup "$ACCOUNT" --port "$STANDALONE_PORT" \
  --bind "$VPN_IP" --pairing-address "$VPN_IP"
```

### 3. เปิด proxy ในบัญชีเจ้าของ Workspace

รันโดยไม่ใช้ sudo เปลี่ยนชื่อ interface ให้ตรงกับเครื่อง และตรวจว่า IP ที่ได้ตรงกับ pairing address ในขั้นก่อน หากมีหลาย IPv4 ให้กำหนด `VPN_IP` เอง เลือก IP ที่มือถือเข้าถึงได้

```bash
VPN_IF=wg0
VPN_IP=$(ip -4 -o addr show dev "$VPN_IF" | awk '{split($4,a,"/"); print a[1]; exit}')
printf 'VPN IP = %s\n' "$VPN_IP"
```

ติดตั้ง [proxy](../orca-mobile-proxy.py) และสร้าง unit จาก [ต้นแบบ](../orca-mobile-ssh.service) โดยแทน `@VPN_IP@` ในสำเนาของบัญชีนี้

```bash
(
  set -eu
  : "${VPN_IP:?Set VPN_IP first}"
  install -d "$HOME/.local/bin" "$HOME/.config/systemd/user"
  install -m 600 orca-mobile-proxy.py "$HOME/.local/bin/"
  sed "s/@VPN_IP@/$VPN_IP/" orca-mobile-ssh.service \
    > "$HOME/.config/systemd/user/orca-mobile-ssh.service"
  systemctl --user daemon-reload
  systemctl --user enable orca-mobile-ssh.service
  systemctl --user restart orca-mobile-ssh.service
)
```

ต้องใช้ `enable` เพราะ wrapper ตรวจ symlink ใน `default.target.wants` เพื่อเลือก SSH runtime เฉพาะบัญชีที่เปิดใช้

### 4. ตรวจและจับคู่

```bash
systemctl --user is-enabled orca-mobile-ssh.service
journalctl --user -u orca-mobile-ssh.service -n 10 --no-pager
ss -ltnp
ORCA_USER_DATA_PATH="$HOME/.orca" /opt/orca-server/current/bin/orca-ide repo list --environment local
orca-server pair --mobile
```

1. ตรวจ log ว่าขึ้น `Listening on VPN_IP:P` และมี listener ทั้ง `127.0.0.1:P` กับ `VPN_IP:P` สถานะ active อย่างเดียวอาจเป็นช่วงรอ VPN หรือ runtime
2. ตรวจว่า QR ระบุ `ws://VPN_IP:P` ต่อ WireGuard บนมือถือ เปิด Orca Mobile → Pair แล้วสแกน QR ใหม่ เลือกโฮสต์ที่เพิ่งจับคู่
3. เปิดโปรเจกต์เดียวกับบนคอมพิวเตอร์ เทียบ path และ worktree กับรายการจาก CLI ตรวจจากมือถือจริงก่อนบันทึกว่าผ่าน

## เมื่อมีปัญหา

| อาการ | วิธีตรวจและแก้ |
|---|---|
| มือถือว่างหรือเห็นงานคนละชุด | ตรวจบัญชีและโฮสต์ที่เลือก ออก QR ใหม่ด้วย `orca-server pair --mobile` โดยไม่ใช้ sudo ทั้ง `sudo orca-server pair USER --mobile` และ `orca-server pair` ยังชี้ไป standalone |
| เชื่อมไม่ได้หลัง reboot | ต่อ SSH จากคอมพิวเตอร์ ตรวจ P ใหม่ ถ้าพอร์ตเปลี่ยนให้ตรวจ firewall และจับคู่ใหม่ |
| log ขึ้น Address already in use | ตรวจเจ้าของพอร์ตด้วย `sudo ss -ltnp` และตรวจว่าไม่มี proxy เก่ารันซ้ำ |
| เปลี่ยน VPN IP | ปรับทั้ง pairing address ใน standalone unit และ IP ใน proxy unit ให้ตรงกัน โหลด unit ใหม่ รีสตาร์ท proxy แล้วออก QR ใหม่ |

### จัดการสิทธิ์และย้อนกลับ

`orca-server devices` และ `orca-server revoke` จัดการ standalone สำหรับ SSH ให้ใช้คำสั่งด้านล่าง หากต้องการเพิกถอนให้แทน DEVICE_ID ด้วย ID ของมือถือที่ตรวจแล้ว

```bash
ORCA_USER_DATA_PATH="$HOME/.orca" /opt/orca-server/current/bin/orca-ide pair devices --environment local
# ORCA_USER_DATA_PATH="$HOME/.orca" /opt/orca-server/current/bin/orca-ide pair revoke DEVICE_ID --environment local
```

หากต้องการกลับไปออก QR สำหรับ standalone ให้รัน `systemctl --user disable --now orca-mobile-ssh.service` แล้วจับคู่ใหม่ การปิด proxy เก็บข้อมูลทั้งสองโปรไฟล์และสิทธิ์ที่เคยให้ไว้
