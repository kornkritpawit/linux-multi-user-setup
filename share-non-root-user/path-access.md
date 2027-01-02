# แบ่งกลุ่มว่าใครใช้ path ไหนได้

ใช้เมื่อหลายคนอยู่ใน VM หรือเครื่องเดียวกัน แต่ไม่ต้องการให้ทุกคนเห็นทุกโฟลเดอร์ หลักคือ **หนึ่ง path ต่อหนึ่งกลุ่ม** แล้วเพิ่มหรือถอดคนออกจากกลุ่ม

คู่มือนี้ใช้แทน [`/workspace` แบบกลุ่มเดียว](README.md#3-โฟลเดอร์ทำงานร่วม-workspace) ซึ่งทุกคนเข้าได้เท่ากัน เลือกอย่างใดอย่างหนึ่ง

## 1. วางแผน

เขียนตารางก่อนสร้าง ตัวอย่างที่ใช้ในคู่มือนี้

| Path | กลุ่มที่อ่านและเขียน | กลุ่มที่อ่านอย่างเดียว | เพดาน |
|---|---|---|---|
| `/workspace/web` | `ws-web`: alice, bob | `ws-web-ro`: carol | 200G |
| `/workspace/data` | `ws-data`: bob, carol | - | 500G |

คนหนึ่งอยู่ได้หลายกลุ่ม ส่วนงานส่วนตัวให้เก็บใน home ซึ่งเป็น `700`

## 2. จำกัดพื้นที่ของแต่ละ path

ทำก่อนตั้งสิทธิ์ เพราะสิทธิ์ต้องตั้งบน filesystem ที่ mount แล้ว ข้ามได้ถ้าไม่ต้องการเพดานราย path

- **VM** เพิ่มดิสก์หนึ่งลูกต่อ path ตาม [storage-vm.md](storage-vm.md#3-สร้างดิสก์) แล้ว mount ที่ `/workspace/web` ขนาดดิสก์คือเพดานของทีม
- **ZFS** `sudo zfs create -o quota=200G -o acltype=posixacl tank/workspace/web`

ถ้าต้องกันไม่ให้คนเดียวใช้หมดทั้งทีม ให้ตั้ง [quota รายคน](storage-quota.md) บน path นั้นเพิ่ม

## 3. สร้าง path และกลุ่ม

ต้องมีคำสั่ง `setfacl` (แพ็กเกจ `acl`) ส่วนนี้สำหรับ `/workspace` ที่ยังไม่มีหรือยังว่าง ถ้าใช้งานอยู่แล้วให้ดู[ข้อ 5](#5-เปลี่ยนจาก-workspace-แบบกลุ่มเดียว)

```bash
sudo mkdir -p /workspace
sudo chown root:root /workspace
sudo chmod 755 /workspace                     # ชั้นบนให้ root เขียนได้คนเดียว

for t in web data; do
  sudo groupadd -f "ws-$t"
  sudo install -d -o root -g "ws-$t" -m 2770 "/workspace/$t"
  sudo setfacl -m "g:ws-$t:rwx,d:g:ws-$t:rwx,d:o::---" "/workspace/$t"
done
```

ชั้นบนต้องเป็นของ root เพราะคนที่เขียน `/workspace` ได้ จะเปลี่ยนชื่อหรือย้ายโฟลเดอร์ของทีมอื่นได้ แม้จะเปิดดูข้างในไม่ได้

ผู้ใช้ทุกคนยังเห็น**ชื่อ**โฟลเดอร์ใน `/workspace` แต่เข้าไม่ได้ ถ้าไม่ต้องการให้เห็นชื่อ ใช้ `sudo chmod 711 /workspace`

ให้อีกกลุ่มอ่านอย่างเดียว

```bash
sudo groupadd -f ws-web-ro
sudo setfacl -R -m g:ws-web-ro:rX /workspace/web
sudo setfacl -R -d -m g:ws-web-ro:rx /workspace/web
```

## 4. เพิ่มและถอดคน

| งาน | คำสั่ง |
|---|---|
| ให้เข้า path | `sudo usermod -aG ws-web alice` |
| ถอดออก | `sudo gpasswd -d alice ws-web` |
| ดูว่าใครเข้าได้ | `getent group ws-web ws-web-ro` |
| ดูว่าคนนี้เข้าอะไรได้ | `id alice` |
| ดูสิทธิ์ของ path | `getfacl /workspace/web` |

มีผลเมื่อ login ใหม่ **ตอนถอดคนออก session ที่เปิดค้างยังเข้าได้อยู่** ให้แจ้งเจ้าตัวเซฟงาน แล้วปิดทุก session ด้วย `sudo loginctl terminate-user alice`

อย่าใส่ผู้ใช้ทั่วไปในกลุ่มที่[เท่ากับ root](README.md#สิทธิ์ที่เท่ากับ-root) และอย่าให้ sudo ใน VM ที่ใช้ร่วมกัน เพราะจะเข้าได้ทุก path

## 5. เปลี่ยนจาก `/workspace` แบบกลุ่มเดียว

`/workspace` แบบเดิมมี default ACL ให้กลุ่ม `workspace` โฟลเดอร์ที่สร้างใหม่ข้างในจึง**เปิดให้ทุกคนต่อโดยอัตโนมัติ** แม้จะตั้งกลุ่มเจ้าของเป็น `ws-web` แล้ว ต้องล้าง ACL เดิมก่อน

ทำตอนไม่มีคนใช้งาน และสำรอง ACL ก่อน ทำทีละโฟลเดอร์ โดย `setfacl -b` จะลบ ACL ของบัญชีอื่น เช่น `dockerdev` หรือ `www-data` ด้วย ถ้ายังต้องใช้ให้ใส่กลับทีหลัง

```bash
sudo getfacl -R -p /workspace | sudo tee /root/workspace-acl.backup >/dev/null

# ชั้นบน
sudo setfacl -b /workspace
sudo chown root:root /workspace
sudo chmod 755 /workspace
sudo chmod g-s /workspace

# โฟลเดอร์ของทีม
sudo groupadd -f ws-web
sudo setfacl -R -b /workspace/web
sudo chgrp -R ws-web /workspace/web
sudo chmod -R g+rwX,o-rwx /workspace/web
sudo find /workspace/web -type d -exec chmod g+s {} +
sudo setfacl -R -m g:ws-web:rwX /workspace/web
sudo setfacl -R -d -m g:ws-web:rwx,o::--- /workspace/web
```

โฟลเดอร์ที่ยังไม่ได้ทำ กลุ่ม `workspace` จะยังเข้าได้ตามเดิม ย้อนกลับด้วย `sudo setfacl --restore=/root/workspace-acl.backup`

## 6. Docker แยกตามทีม

[Docker กลาง](docker/docker-share-workspace.md)ตัวเดียว**ข้ามการแบ่ง path ได้** เพราะ container ทำงานในนาม `dockerdev` ทุกคนที่ใช้ daemon นั้นจึงเข้าได้ทุก path ที่ `dockerdev` เข้าได้ ให้แยก daemon ทีมละตัวแทน

```text
alice, bob  (ws-web)  → /run/dockerdev-web/docker.sock  → dockerdev-web  → /workspace/web
bob, carol  (ws-data) → /run/dockerdev-data/docker.sock → dockerdev-data → /workspace/data
```

ลง Docker Engine และแพ็กเกจ rootless ตาม[ข้อ 0 และ 1 ของคู่มือ Docker](docker/docker-share-workspace.md#ติดตั้ง-ผู้ดูแล) ก่อน แล้วติดตั้ง [unit](docker/files/dockerdev-socket@.service) ครั้งเดียว จากโฟลเดอร์ของคู่มือนี้

```bash
sudo install -m 644 docker/files/dockerdev-socket@.service /etc/systemd/system/
sudo systemctl daemon-reload
```

ทำซ้ำทีละทีม ชื่อทีมต้องตรงกับกลุ่ม `ws-TEAM` และโฟลเดอร์ `/workspace/TEAM`

```bash
TEAM=web
sudo useradd -m -s /bin/bash "dockerdev-$TEAM"
sudo chmod 700 "/home/dockerdev-$TEAM"
grep "^dockerdev-$TEAM:" /etc/subuid /etc/subgid      # ต้องมีทั้งสองไฟล์
sudo loginctl enable-linger "dockerdev-$TEAM"

# ให้ daemon เข้าได้เฉพาะ path ของทีม
sudo setfacl -R -m "u:dockerdev-$TEAM:rwX" "/workspace/$TEAM"
sudo setfacl -R -d -m "u:dockerdev-$TEAM:rwx" "/workspace/$TEAM"

sudo machinectl shell "dockerdev-$TEAM@" /usr/bin/dockerd-rootless-setuptool.sh install --force
sudo systemctl enable --now "dockerdev-socket@$TEAM.service"
sudo ls -l "/run/dockerdev-$TEAM/docker.sock"
```

สมาชิกในทีมตั้ง context ของตัวเองครั้งเดียว คนที่อยู่หลายทีมสร้างหลาย context แล้วสลับด้วย `docker context use`

```bash
docker context create web --docker host=unix:///run/dockerdev-web/docker.sock
docker context use web
```

คนที่เข้ากลุ่ม `ws-web` จะใช้ Docker ของทีมได้ด้วย ส่วนกลุ่มอ่านอย่างเดียว `ws-web-ro` ใช้ไม่ได้ ซึ่งถูกต้องแล้ว เพราะคนที่คุม container ได้จะเขียน path ของทีมได้

ข้อควรรู้

- **อย่าเพิ่มบัญชี `dockerdev-*` เข้า path ของทีมอื่น** และอย่าใช้ร่วมกับ Docker กลางที่เข้าได้ทั้ง `/workspace`
- คนในทีมเดียวกันเห็นและคุม container ของกันทั้งหมด รวมค่า environment
- พอร์ตของเครื่องใช้ร่วมกันทุกทีม ถ้าชนจะขึ้น `address already in use` ให้แบ่งช่วงพอร์ต เช่น web ใช้ 8100-8199 และ data ใช้ 8200-8299 และ container ที่เปิดพอร์ตที่ `127.0.0.1` ผู้ใช้ทุกคนในเครื่องยังต่อได้
- แต่ละทีมเก็บ image แยกกัน จึงใช้ดิสก์มากขึ้น image และ volume อยู่ใน `/home/dockerdev-TEAM` ไม่นับในเพดานของ `/workspace/TEAM` ให้[จำกัดแยก](storage-quota.md#4-จำกัด-docker-กลาง) เช่น เพิ่มดิสก์ VM แล้ว mount ที่ `/home/dockerdev-web` ก่อนติดตั้ง daemon
- ถ้าข้อมูลเป็นความลับสูง ให้แยก VM ต่อทีม เพราะ daemon ทุกตัวยังใช้ kernel และ `/tmp` ร่วมกัน

## 7. ตรวจผล

```bash
sudo -u alice sh -c 'touch /workspace/web/.t && rm /workspace/web/.t && echo ok'
sudo -u alice ls /workspace/data
sudo -u carol ls /workspace/web
sudo -u carol touch /workspace/web/.t
sudo -u alice mv /workspace/web /workspace/web2
```

| คำสั่ง | ผลที่ต้องได้ |
|---|---|
| alice เขียน `web` | `ok` |
| alice เปิด `data` | `Permission denied` |
| carol เปิด `web` | เห็นรายชื่อไฟล์ |
| carol เขียน `web` | `Permission denied` |
| alice เปลี่ยนชื่อ `web` | `Permission denied` |

ถ้าเพื่อนในทีมแก้ไฟล์ที่ย้ายมาด้วย `mv` หรือ `cp -p` ไม่ได้ ให้รัน `sudo setfacl -R -m g:ws-web:rwX PATH` กับไฟล์นั้น

ตรวจ Docker ของทีมหลัง login ใหม่

```bash
sudo -u alice docker -H unix:///run/dockerdev-web/docker.sock run --rm -v /workspace:/w busybox ls /w/web
sudo -u alice docker -H unix:///run/dockerdev-web/docker.sock run --rm -v /workspace:/w busybox ls /w/data
sudo -u alice docker -H unix:///run/dockerdev-data/docker.sock ps
```

| คำสั่ง | ผลที่ต้องได้ |
|---|---|
| container ของทีม web เปิด `web` | เห็นรายชื่อไฟล์ |
| container ของทีม web เปิด `data` | `Permission denied` |
| alice ใช้ Docker ของทีม data | `permission denied` |
