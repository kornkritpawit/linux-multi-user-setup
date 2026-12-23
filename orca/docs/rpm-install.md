# ติดตั้ง Orca ด้วย RPM บน RHEL / Rocky / Alma

ทางสำรองเมื่อ [`orca-server.sh`](../README.md) ใช้บนเครื่องนั้นไม่ได้ RPM เป็นแพ็กเกจของแอปเต็มจึงดึง library กราฟิกมาด้วย แต่คู่มือนี้ใช้แค่ส่วน server ผ่าน command line บันทึกนี้มาจากการติดตั้ง v1.4.304 บน Rocky Linux 10

## ติดตั้ง

```bash
VERSION=1.4.304
RPM="orca-ide-$VERSION.x86_64.rpm"
curl -fLO "https://github.com/stablyai/orca/releases/download/v$VERSION/$RPM"
SHA=$(curl -fsSL "https://api.github.com/repos/stablyai/orca/releases/tags/v$VERSION" |
  jq -r --arg n "$RPM" '.assets[] | select(.name==$n) | .digest | sub("^sha256:";"")')
echo "$SHA  $RPM" | sha256sum -c - && sudo dnf install "./$RPM"
```

RPM รุ่นนี้ไม่ได้เซ็นชื่อ จึงต้องตรวจ sha256 ทุกครั้ง

RHEL 10 ไม่มี `xdotool` และ `xorg-x11-server-Xvfb` ทำให้ `dnf` ติดตั้งไม่ผ่าน ถ้ายอมรับว่าฟีเจอร์ที่ต้องใช้จอจะใช้ไม่ได้ ให้ลงแบบข้าม dependency

```bash
sudo dnf install libsecret dbus-x11 libXScrnSaver xclip xdg-utils python3-gobject
sudo rpm -ivh --nodeps "$RPM"
```

คำสั่งของแพ็กเกจชื่อ `orca-ide` เพราะ `/usr/bin/orca` เป็นชื่อของ GNOME screen reader

## เปิดเป็น service ให้ผู้ใช้

ให้เจ้าของบัญชี login ผ่าน SSH แล้วรัน เลือกพอร์ตที่ไม่ซ้ำกับคนอื่น

```bash
IP=10.0.0.10
PORT=6801
orca-ide serve service install --port "$PORT" --bind "$IP" --pairing-address "$IP"

mkdir -p ~/.config/systemd/user/orca-serve.service.d
printf '[Service]\nEnvironment=ORCA_SERVE_RUNTIME=orcad\n' \
  > ~/.config/systemd/user/orca-serve.service.d/override.conf
systemctl --user daemon-reload
systemctl --user enable orca-serve.service
systemctl --user restart orca-serve.service
```

- ถ้าไม่ตั้ง `ORCA_SERVE_RUNTIME=orcad` บนเครื่องที่ไม่มีจอ service จะ active แต่ไม่เปิดพอร์ต
- `--pairing-address` เป็นแค่ที่อยู่ที่บอก client ต้องใส่ `--bind` ด้วยจึงจะฟังที่ IP นั้น
- ใส่ `--port` เสมอ ไม่เช่นนั้น Orca จะเลือกพอร์ตเองและอาจเปลี่ยนไปเมื่อพอร์ตชน
- ครั้งแรกใช้เวลา 20–40 วินาทีและพื้นที่ราว 400 MB ต่อผู้ใช้

จากนั้นผู้ดูแลเปิด linger ด้วย `sudo loginctl enable-linger USER` และเปิด [firewall](../README.md#firewall)

```bash
orca-ide status
orca-ide pair --address "$IP"              # คอมพิวเตอร์
orca-ide pair --mobile --address "$IP"     # มือถือ
orca-ide pair devices
orca-ide pair revoke DEVICE_ID
```

service เก็บข้อมูลใน `~/.config/orca` ส่วน SSH target ใช้ `~/.orca` ให้แยกกันไว้ตามนี้ ถ้าเปิด terminal ผ่าน SSH target ของ Orca แล้วรันคำสั่งข้างบน อาจไปคุยกับ runtime ของ SSH แทน ให้รันจาก SSH ปกติ

## ถอน

```bash
orca-ide serve service uninstall       # แต่ละผู้ใช้
sudo dnf remove orca-ide               # หลังทุกคนเลิกใช้แล้ว
```

ข้อมูลใน home ยังอยู่จนกว่าจะลบเอง
