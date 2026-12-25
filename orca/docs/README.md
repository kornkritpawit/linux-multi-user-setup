# ใช้งานชุดเดียวกันบนคอมพิวเตอร์และ Orca Mobile

เมื่อผู้ใช้ต้องการทำงานที่เปิดผ่าน SSH ต่อบนมือถือ ให้ทั้งสองเครื่องเชื่อม **SSH runtime เดียวกันของบัญชี Linux เดียวกันบน server เดียวกัน** วิธีนี้ใช้ข้อมูลชุดเดียวใน `~/.orca` โดยไม่มีการคัดลอกไฟล์หรือรวมประวัติจาก `~/.config/orca` หน้าตาและฟีเจอร์ที่แสดงอาจต่างกันตามแอป

```text
Desktop Orca → SSH target ────────────────────┐
                                             ↓
Orca Mobile → WireGuard → VPN_IP:M → proxy → 127.0.0.1:P → ~/.orca
```

- **M** คือพอร์ตฝั่ง VPN ที่กำหนดเองและคงที่ มือถือจำเลขนี้
- **P** คือพอร์ตที่ Orca เลือกเองทุกครั้งที่ runtime เริ่ม เปลี่ยนได้ proxy อ่านค่าล่าสุดจาก `~/.orca/orca-runtime.json` ทุกครั้งที่มีการเชื่อมต่อ

## ทำไมต้องแยก M กับ P

P แจกตามลำดับที่ runtime ขึ้น ใครขึ้นก่อนได้เลขแรกที่ว่าง ถ้า runtime ของหลายบัญชีรีสตาร์ทพร้อมกัน เช่นตอน Orca อัปเดต เลขอาจสลับกันได้

| | ก่อนอัปเดต | หลังอัปเดต |
|---|---|---|
| alice | 6800 | 6801 |
| bob | 6801 | 6800 |

ถ้ามือถือหรือ proxy ผูกกับ P โดยตรง มือถือของ bob จะไปถึง Orca ของ alice และเข้าไม่ได้ ส่วน M ที่คงที่ไม่ได้รับผลจากการสลับนี้

## กติกา

- เปิด proxy แยกตามบัญชีด้วย systemd user service และ bind เฉพาะ IPv4 ของ VPN จำกัด firewall ให้เฉพาะอุปกรณ์ VPN ที่ได้รับอนุญาต
- กำหนด M ให้แต่ละบัญชีหนึ่งเลขแล้วไม่เปลี่ยน ห้ามเขียนสคริปต์ที่ระบุ P ตายตัว และห้ามรัน proxy ด้วยมือแทน service
- ตรวจทุกบัญชีที่ใช้ VPN IP เดียวกันก่อนจองพอร์ต M ต้องไม่ซ้ำกับ proxy ของบัญชีอื่น และไม่ซ้ำกับพอร์ต standalone ซึ่งมีค่าเริ่มต้นเป็น `6800 + UID − 999` ห้ามหยุดบริการของบัญชีอื่นเอง
- ออก QR จากบัญชีเจ้าของ SSH โดยตรง เก็บ QR, pairing link และไฟล์ `orca-runtime.json` เป็นความลับ ห้ามใส่ในคู่มือหรือ log
- หลัง reboot ให้เปิด SSH target จากคอมพิวเตอร์อีกครั้งเพื่อเริ่ม runtime แม้ proxy จะเริ่มอัตโนมัติแล้วก็ตาม

## เมื่อ Orca อัปเดต

SSH runtime รีสตาร์ทเมื่อเปลี่ยนเวอร์ชัน ซึ่งน่าจะเริ่มจาก Orca บนคอมพิวเตอร์ที่ต่อ SSH เข้ามาด้วยแอปรุ่นใหม่กว่า ทุกเครื่องที่ใช้บัญชี Linux เดียวกันใช้ runtime ตัวเดียวกัน จึงหลุดชั่วคราวพร้อมกัน

- ให้แต่ละคนต่อเฉพาะบัญชี Linux ของตัวเอง ไม่ตั้ง SSH target ของบัญชีคนอื่นไว้ เพราะเครื่องเดียวอาจทำให้ runtime ของหลายบัญชีรีสตาร์ทพร้อมกัน
- ถ้าต้องใช้บัญชีร่วมกัน ให้นัดกันก่อนอัปเดตแอป
- หลังอัปเดต M ต้องเท่าเดิม ถ้ามือถือไม่กลับมาเอง ให้ปิดแล้วเปิดแอป ก่อนจะแก้พอร์ตหรือจับคู่ใหม่

ตรวจว่ารีสตาร์ทเพราะอัปเดตหรือไม่ จากบัญชีเจ้าของ runtime

```bash
cat ~/.orca-remote/orcad-active.json      # activatedAt, previousAppVersion → activeAppVersion
sudo journalctl -u ssh --since today | grep Accepted      # เครื่องที่ต่อเข้ามาก่อนเวลานั้น
journalctl --user -u orca-mobile-ssh.service -n 20 --no-pager
```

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

ต้องเห็น `ws://127.0.0.1:P` และ listener ตรงกัน หากไม่มีไฟล์ให้ตรวจ SSH target และชื่อบัญชีก่อน จากนั้นเลือก M ที่ยังไม่มีใครใช้บน VPN IP แล้วจดไว้ในทะเบียนพอร์ตของเครื่อง

### 2. เตรียมคำสั่ง orca-server

ต้องมี binary ที่ `/opt/orca-server/current/bin/orca-ide` และ [สคริปต์](../orca-server.sh) รุ่นที่อ่าน IP กับ M จาก `orca-mobile-ssh.service` บัญชีที่ใช้แค่ SSH กับมือถือไม่ต้องมี standalone

```bash
grep -F 'has no fixed port' /usr/local/bin/orca-server
```

ถ้าไม่พบ ให้ผู้ดูแลติดตั้ง หากมี wrapper เดิมให้ตรวจความต่างก่อนแทนที่เพราะใช้ร่วมกันทุกบัญชี ต้องเปิด linger ด้วย ไม่เช่นนั้น proxy จะหยุดเมื่อบัญชีนั้น logout และไม่ขึ้นเองหลัง reboot

```bash
ACCOUNT=alice
sudo ./orca-server.sh install-binary
sudo install -m 755 orca-server.sh /usr/local/bin/orca-server
sudo loginctl enable-linger "$ACCOUNT"
```

### 3. เปิด proxy ในบัญชีเจ้าของ Workspace

รันโดยไม่ใช้ sudo เปลี่ยนชื่อ interface ให้ตรงกับเครื่อง และใส่ M ที่เลือกไว้ใน `LISTEN_PORT` หากมีหลาย IPv4 ให้กำหนด `VPN_IP` เอง เลือก IP ที่มือถือเข้าถึงได้

```bash
VPN_IF=wg0
VPN_IP=$(ip -4 -o addr show dev "$VPN_IF" | awk '{split($4,a,"/"); print a[1]; exit}')
LISTEN_PORT=6810
printf 'Mobile endpoint = %s:%s\n' "$VPN_IP" "$LISTEN_PORT"
ss -ltn "sport = :$LISTEN_PORT"      # ต้องไม่มีใครใช้บน VPN IP
```

ติดตั้ง [proxy](../orca-mobile-proxy.py) และสร้าง unit จาก [ต้นแบบ](../orca-mobile-ssh.service) โดยแทน `@VPN_IP@` และ `@LISTEN_PORT@` ในสำเนาของบัญชีนี้

```bash
(
  set -eu
  : "${VPN_IP:?Set VPN_IP first}" "${LISTEN_PORT:?Set LISTEN_PORT first}"
  install -d "$HOME/.local/bin" "$HOME/.config/systemd/user"
  install -m 600 orca-mobile-proxy.py "$HOME/.local/bin/"
  sed "s/@VPN_IP@/$VPN_IP/; s/@LISTEN_PORT@/$LISTEN_PORT/" orca-mobile-ssh.service \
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

1. ตรวจ log ว่าขึ้น `Listening on VPN_IP:M` และมี listener ทั้ง `127.0.0.1:P` กับ `VPN_IP:M` สถานะ active อย่างเดียวอาจเป็นช่วงรอ VPN
2. ตรวจว่า QR ระบุ `ws://VPN_IP:M` ต่อ WireGuard บนมือถือ เปิด Orca Mobile → Pair แล้วสแกน QR ใหม่ เลือกโฮสต์ที่เพิ่งจับคู่
3. เปิดโปรเจกต์เดียวกับบนคอมพิวเตอร์ เทียบ path และ worktree กับรายการจาก CLI ตรวจจากมือถือจริงก่อนบันทึกว่าผ่าน

## เมื่อมีปัญหา

| อาการ | วิธีตรวจและแก้ |
|---|---|
| มือถือว่างหรือเห็นงานคนละชุด | ตรวจบัญชีและโฮสต์ที่เลือก ออก QR ใหม่ด้วย `orca-server pair --mobile` โดยไม่ใช้ sudo ทั้ง `sudo orca-server pair USER --mobile` และ `orca-server pair` ยังชี้ไป standalone |
| มือถือเข้าไม่ได้หลัง Orca อัปเดตหรือรีสตาร์ท | ตรวจว่า `ExecStart` ใน `orca-mobile-ssh.service` มีทั้ง IP และ M ถ้ามีแค่ IP แปลว่าเป็นรุ่นเก่าที่ย้ายพอร์ตตาม P ให้ทำขั้นที่ 3 ใหม่ ใช้ M เท่ากับพอร์ตที่มือถือจับคู่ไว้จะได้ไม่ต้องจับคู่ใหม่ |
| log ขึ้น No SSH runtime for this connection | proxy ปกติ แต่ runtime ของบัญชีนี้ไม่ได้รัน ให้ต่อ SSH จากคอมพิวเตอร์ |
| เชื่อมไม่ได้หลัง reboot | ต่อ SSH จากคอมพิวเตอร์เพื่อเริ่ม runtime และตรวจ linger ด้วย `loginctl show-user USER -p Linger` M ไม่เปลี่ยน จึงไม่ต้องแก้ firewall หรือจับคู่ใหม่ |
| log ขึ้น Waiting for ... address already in use | มีบริการอื่นใช้ VPN_IP:M อยู่ ตรวจเจ้าของพอร์ตด้วย `sudo ss -ltnp` และตรวจว่าไม่มี proxy เก่ารันซ้ำ |
| เปลี่ยน VPN IP | ปรับ IP ใน proxy unit และ pairing address ใน standalone unit ถ้ามี โหลด unit ใหม่ รีสตาร์ท proxy แล้วออก QR ใหม่ |

### จัดการสิทธิ์และย้อนกลับ

`orca-server devices` และ `orca-server revoke` จัดการ standalone สำหรับ SSH ให้ใช้คำสั่งด้านล่าง หากต้องการเพิกถอนให้แทน DEVICE_ID ด้วย ID ของมือถือที่ตรวจแล้ว

```bash
ORCA_USER_DATA_PATH="$HOME/.orca" /opt/orca-server/current/bin/orca-ide pair devices --environment local
# ORCA_USER_DATA_PATH="$HOME/.orca" /opt/orca-server/current/bin/orca-ide pair revoke DEVICE_ID --environment local
```

หากต้องการกลับไปออก QR สำหรับ standalone ให้รัน `systemctl --user disable --now orca-mobile-ssh.service` แล้วจับคู่ใหม่ การปิด proxy เก็บข้อมูลทั้งสองโปรไฟล์และสิทธิ์ที่เคยให้ไว้
