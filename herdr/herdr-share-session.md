# แชร์ Herdr session ให้หลายคนใช้พร้อมกัน

ทุกคนเข้า session `share` เดียวกัน เห็น pane เดียวกัน และทำงานต่อจากกันได้ ทดสอบกับ Herdr 0.9.5

> **คนที่เข้า session ได้จะมีสิทธิ์เท่าบัญชีเจ้าของ session** เพราะทุก pane เป็น shell ของบัญชีนั้น
> ใช้บัญชีกลางที่ไม่มี sudo เสมอ ถ้าแชร์ session ของผู้ดูแล เท่ากับให้ root กับทุกคน

## ทำไมต้องใช้บัญชีกลาง

Herdr แยก server ตามผู้ใช้ Linux เก็บ socket ไว้ใน `~/.config/herdr/sessions/<name>/` และตั้งสิทธิ์เป็น `0600` ทุกครั้งที่เริ่ม การ `chmod` socket หรือย้ายไปโฟลเดอร์กลางจึงไม่คงอยู่ คู่มือนี้ให้บัญชี `herdrshare` เป็นเจ้าของ session แล้วให้สมาชิกเข้าผ่าน sudo ที่จำกัดไว้เฉพาะบัญชีนั้น

```text
alice, bob (กลุ่ม herdrusers) → sudo -u herdrshare herdr → session "share"
```

## ติดตั้ง (ผู้ดูแล)

ตั้ง `/workspace` ตาม [คู่มือเพิ่มผู้ใช้](../share-non-root-user/README.md#3-โฟลเดอร์ทำงานร่วม-workspace) ก่อน แล้วรันจากโฟลเดอร์นี้

### 1. บัญชีกลาง

```bash
sudo useradd -m -s /bin/bash herdrshare
sudo chmod 700 /home/herdrshare
sudo usermod -aG workspace herdrshare
sudo loginctl enable-linger herdrshare
sudo -iu herdrshare sh -c 'curl -fsSL https://herdr.dev/install.sh | sh'
sudo ls -l /home/herdrshare/.local/bin/herdr
```

ถ้าตัวติดตั้งวาง binary ไว้ที่อื่น ให้แก้ path ใน `herdr-share`, `herdr-share.service` และ sudoers ให้ตรงกัน ห้ามใส่บัญชีนี้ในกลุ่ม `sudo`, `wheel` หรือ `docker`

### 2. รัน server ด้วย systemd

```bash
sudo -u herdrshare mkdir -p /home/herdrshare/.config/systemd/user
sudo install -o herdrshare -g herdrshare -m 644 herdr-share.service \
  /home/herdrshare/.config/systemd/user/
sudo systemctl --user -M herdrshare@ daemon-reload
sudo systemctl --user -M herdrshare@ enable --now herdr-share.service
```

อย่าเริ่ม server ด้วย `setsid` หรือจาก terminal ของ IDE หรือ agent เมื่อโปรแกรมแม่จบ server อาจโดนปิดไปด้วยพร้อมทุก pane

### 3. สิทธิ์ของสมาชิก

```bash
sudo groupadd -f herdrusers
sudo usermod -aG herdrusers alice
sudo install -m 755 herdr-share /usr/local/bin/herdr-share

tmp=$(mktemp)
echo '%herdrusers ALL=(herdrshare) NOPASSWD: /home/herdrshare/.local/bin/herdr' > "$tmp"
sudo visudo -cf "$tmp" && sudo install -o root -g root -m 440 "$tmp" /etc/sudoers.d/herdr-share
rm -f "$tmp"
```

`(herdrshare)` คือส่วนที่จำกัดสิทธิ์จริง ส่วนสคริปต์ `herdr-share` เป็นทางลัดให้พิมพ์สั้นลงเท่านั้น

## ใช้งาน

สมาชิก login ใหม่หนึ่งครั้งหลังถูกเพิ่มเข้ากลุ่ม แล้วรันใน terminal จริง

```bash
herdr-share                    # เข้า session
herdr-share workspace list
herdr-share pane list
```

- ออกโดยไม่ปิดงานด้วย `Ctrl-b q`
- แต่ละคนดูคนละ workspace หรือ tab ได้ ถ้าดู tab เดียวกัน ขนาด pane จะตามคนที่ใช้งานล่าสุด
- login ของเครื่องมือในบัญชีกลาง เช่น git หรือ AI agent จะใช้ร่วมกันทุกคน อย่า login บัญชีส่วนตัวไว้

ถ้าเข้าจากเครื่องตัวเองโดยตรง ให้เพิ่ม public key ของสมาชิกแต่ละคนใน `~herdrshare/.ssh/authorized_keys` แล้วใช้

```bash
herdr --remote herdrshare@SERVER --session share
```

## ดูแลระบบ

```bash
sudo systemctl --user -M herdrshare@ status herdr-share.service
sudo systemctl --user -M herdrshare@ restart herdr-share.service    # ทุก process ใน pane จะหยุด
sudo tail /home/herdrshare/.config/herdr/sessions/share/herdr-server.log
```

- **หลัง restart Herdr คืนเฉพาะ workspace, pane และ cwd ไม่รันคำสั่งเดิมให้** service ที่ต้องอยู่ตลอดควรเป็น systemd unit ของตัวเอง แล้วใช้ pane ดู log แทน
- ใช้ `systemctl` หยุด server แทน `herdr server stop` ซึ่งถ้าไม่ระบุ session จะไปหยุด session `default` ของบัญชีนั้น
- ถ้า unit ไม่ทำงาน ให้แก้ที่ unit ก่อน อย่า attach ด้วยมือ เพราะ Herdr จะเปิด server ใหม่ใต้ terminal นั้นและแย่ง socket

## ตรวจผล

| คำสั่งที่รันเป็น alice | ผลที่ต้องได้ |
|---|---|
| `herdr-share workspace list` | ได้ JSON ของ workspace |
| `sudo -n -u herdrshare id` | ถูกปฏิเสธ |
| `sudo -n id` | ถูกปฏิเสธ |
| `sudo -n -l` ใน pane ของ session กลาง | บัญชี `herdrshare` ไม่มีสิทธิ์ sudo |

ถ้าขึ้น `terminal reported a zero-sized grid` แปลว่ารันผ่าน pty ที่ไม่มีขนาด เช่น `script` ให้รันใน terminal ปกติ

## ย้อนกลับ

```bash
sudo systemctl --user -M herdrshare@ disable --now herdr-share.service
sudo rm /etc/sudoers.d/herdr-share /usr/local/bin/herdr-share
sudo loginctl disable-linger herdrshare
```
