# ใช้ Docker ร่วมกันโดยไม่ให้ root

> **สมาชิกกลุ่ม `docker` เท่ากับ root** เพราะสั่ง `docker run -v /:/host ...` เพื่ออ่านและแก้ไฟล์ทั้งเครื่องได้ Docker ไม่มีตัวเลือกจำกัด path ที่ mount รายผู้ใช้

## เลือกรูปแบบ

| รูปแบบ | ใครคุม container ได้ | เหมาะกับ |
|---|---|---|
| Rootful (กลุ่ม `docker`) | ผู้ดูแลเครื่อง | production และผู้ที่มี root อยู่แล้ว |
| Rootless รายคน | เจ้าของคนเดียว | งานแยกกัน หรือมีความลับใน container |
| **Rootless กลาง** (คู่มือนี้) | ทุกคนในกลุ่ม `dockershare` | ทีมที่ `compose up/down` stack เดียวกันใน `/workspace` |
| [Rootless รายทีม](../path-access.md#6-docker-แยกตามทีม) | คนในกลุ่มของทีมนั้น | หลายทีมที่เข้าได้คนละ path |

แบบรายคน ให้ลงแพ็กเกจตามข้อ 1 เปิด linger แล้วให้ผู้ใช้ login ผ่าน SSH และรัน `dockerd-rootless-setuptool.sh install --force` เอง

```text
alice, bob (กลุ่ม dockershare)
   → /run/dockerdev/docker.sock → rootless dockerd ของบัญชี dockerdev → /workspace
```

daemon กลางรันเป็น `dockerdev` ซึ่งเป็นบัญชีธรรมดา container จึงเข้าถึงได้เท่าที่ `dockerdev` เข้าถึงได้

## ติดตั้ง (ผู้ดูแล)

ต้องใช้ systemd และ cgroup v2 และควรตั้ง `/workspace` ตาม [คู่มือเพิ่มผู้ใช้](../README.md#3-โฟลเดอร์ทำงานร่วม-workspace) ก่อน

### 0. Docker Engine

ข้ามได้ถ้ามี `docker-ce` อยู่แล้ว ต้องใช้แพ็กเกจจาก repo ของ Docker เพราะขั้นถัดไปต้องใช้ `docker-ce-rootless-extras`

```bash
# Debian / Ubuntu
sudo apt update && sudo apt install -y ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
. /etc/os-release
sudo curl -fsSL "https://download.docker.com/linux/$ID/gpg" -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/$ID $VERSION_CODENAME stable" |
  sudo tee /etc/apt/sources.list.d/docker.list >/dev/null
sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
```

```bash
# RHEL / Rocky / Alma
sudo dnf install -y dnf-plugins-core
sudo dnf config-manager --add-repo https://download.docker.com/linux/rhel/docker-ce.repo
sudo dnf install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
```

ตัวติดตั้งจะสร้างกลุ่ม `docker` ให้ด้วย **อย่าเพิ่มผู้ใช้ทั่วไปเข้ากลุ่มนี้** ถ้าผู้ดูแลจะใช้ rootful daemon เอง ให้เปิดด้วย `sudo systemctl enable --now docker` ถ้าไม่ใช้ ปิดได้ด้วย `sudo systemctl disable --now docker.service docker.socket`

### 1. แพ็กเกจสำหรับ rootless

```bash
# Debian / Ubuntu
sudo apt install docker-ce-rootless-extras uidmap slirp4netns passt systemd-container socat acl

# RHEL / Rocky / Alma
sudo dnf install docker-ce-rootless-extras shadow-utils slirp4netns fuse-overlayfs passt systemd-container socat acl
```

### 2. บัญชี daemon และกลุ่ม

```bash
sudo useradd -m -s /bin/bash dockerdev      # ไม่ใช้ -r เพราะอาจไม่ได้ช่วง subuid
sudo chmod 700 /home/dockerdev
grep '^dockerdev:' /etc/subuid /etc/subgid  # ต้องมีทั้งสองไฟล์ อย่างน้อย 65536
sudo groupadd -f dockershare
sudo loginctl enable-linger dockerdev
```

ห้ามให้ `dockerdev` มี sudo หรืออยู่ในกลุ่ม `docker` และอย่าเก็บความลับใน home ของบัญชีนี้ เพราะสมาชิก `dockershare` ทุกคนทำงานในนามบัญชีนี้ได้

### 3. Rootless daemon

ใช้ `machinectl shell` เพราะ `sudo su` ไม่ได้เปิด systemd user session ให้ ส่วน `--force` จำเป็นเมื่อมี rootful daemon รันอยู่ด้วย และไม่กระทบ daemon เดิม

```bash
sudo machinectl shell dockerdev@ /usr/bin/dockerd-rootless-setuptool.sh install --force
sudo machinectl shell dockerdev@ /usr/bin/systemctl --user --no-pager status docker
```

### 4. สิทธิ์ใน `/workspace`

```bash
sudo setfacl -R -m u:dockerdev:rwX /workspace
sudo setfacl -R -d -m u:dockerdev:rwx /workspace
```

ต้องให้ ACL กับตัวบัญชี การเพิ่ม `dockerdev` เข้ากลุ่ม `workspace` ไม่พอ เพราะ process ใน container ไม่ได้รับ supplementary group ของ host

### 5. Socket ของกลุ่ม

รันจากโฟลเดอร์นี้ ใช้ [unit](files/dockerdev-socket.service) ที่ให้มา

```bash
sudo install -m 644 files/dockerdev-socket.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now dockerdev-socket.service
sudo ls -l /run/dockerdev/docker.sock       # srw-rw---- dockerdev dockershare
```

## เพิ่มผู้ใช้

```bash
sudo usermod -aG dockershare alice
sudo gpasswd -d alice docker                # ถ้าเคยอยู่ในกลุ่ม docker
```

การถอดออกจากกลุ่ม `docker` ยังไม่มีผลกับ session ที่เปิดอยู่ รวมถึงงานที่รันค้างและ service ของผู้ใช้ ให้แจ้งเจ้าตัวเซฟงานก่อน แล้วปิดทุก session ด้วย `sudo loginctl terminate-user alice`

จากนั้นผู้ใช้ login ใหม่และตั้ง context ของตัวเองครั้งเดียว

```bash
docker context create shared --docker host=unix:///run/dockerdev/docker.sock
docker context use shared
```

เครื่องมือที่ไม่อ่าน context เช่น SDK บางตัว ให้ตั้ง `export DOCKER_HOST=unix:///run/dockerdev/docker.sock` ใน `~/.bashrc` ของผู้ใช้คนนั้น อย่าตั้งให้ทั้งเครื่อง เพราะคำสั่ง `docker` ของผู้ดูแลจะสลับจาก rootful มาที่ daemon นี้โดยไม่รู้ตัว

## ตรวจผล

รันในบัญชีผู้ใช้หลัง login ใหม่

```bash
docker info --format '{{.SecurityOptions}}'
docker run --rm -v /:/host busybox ls /host/root
docker -H unix:///var/run/docker.sock ps
echo hello | docker run --rm -i busybox cat
docker run --rm -v /workspace:/w busybox sh -c 'touch /w/.t && rm /w/.t && echo ok'
```

| คำสั่ง | ผลที่ต้องได้ |
|---|---|
| `docker info` | มี `name=rootless` |
| `ls /host/root` | `Permission denied` |
| socket ของ rootful | `permission denied` |
| `echo hello \| docker run -i` | `hello` |
| เขียน `/workspace` | `ok` |

ปิดท้ายด้วยการให้ผู้ใช้คนหนึ่ง `docker compose up -d` แล้วอีกคน `docker compose down`

## ข้อจำกัดที่ต้องยอมรับ

- สมาชิก `dockershare` เห็นและคุม container ของกันทั้งหมด รวม environment, log, `exec` และการลบ ใครมีความลับให้ใช้ rootless รายคน
- container อ่านทุกไฟล์ที่ `dockerdev` อ่านได้ home ของทุกคนจึงต้องเป็น `700`
- root ใน container คือ `dockerdev` บน host ส่วน user อื่นใน container จะเป็น subuid ซึ่งเขียน `/workspace` ไม่ได้ และไฟล์ที่สร้างใน volume จะเป็นของเลข UID สูง ๆ image ที่ไม่ได้รันเป็น root อาจต้องใส่ `user: "0:0"` ใน compose
- image, volume และไฟล์จาก container ไม่นับใน quota ของผู้ใช้ ต้อง[จำกัดพื้นที่ของ daemon แยก](../storage-quota.md#4-จำกัด-docker-กลาง)
- เปิดพอร์ตต่ำกว่า 1024 ไม่ได้ ให้ใช้พอร์ตสูงแล้วส่งผ่าน [nginx](../nginx/README.md) และระบุ `127.0.0.1:8080:80` เพื่อไม่ให้พอร์ตเปิดออกทุก interface

## แก้ปัญหา

| อาการ | วิธีแก้ |
|---|---|
| pull image แล้ว timeout ทั้งที่ host ออกเน็ตได้ | ลองเปลี่ยน network driver เป็น pasta ตามด้านล่าง |
| `permission denied` ที่ `/run/dockerdev/docker.sock` | ยังไม่ได้ login ใหม่หลังเพิ่มกลุ่ม ตรวจด้วย `id` |
| ต่อ socket ได้แต่ไม่มีคำตอบ | rootless daemon ไม่ทำงาน ตรวจตามข้อ 3 |
| `fork/exec /proc/self/exe: operation not permitted` | ดู [คู่มือแก้ปัญหา rootless](https://docs.docker.com/engine/security/rootless/troubleshoot/) เรื่อง AppArmor และ user namespace |

เปลี่ยนเป็น pasta (เอกสาร Docker ยังระบุเป็น experimental)

```bash
sudo machinectl shell dockerdev@ /bin/bash -c '
mkdir -p ~/.config/systemd/user/docker.service.d
cat > ~/.config/systemd/user/docker.service.d/override.conf <<CONF
[Service]
Environment="DOCKERD_ROOTLESS_ROOTLESSKIT_NET=pasta"
Environment="DOCKERD_ROOTLESS_ROOTLESSKIT_PORT_DRIVER=implicit"
CONF
systemctl --user daemon-reload && systemctl --user restart docker'
```

## ถ้ายังต้องใช้ rootful daemon

AuthZ plugin ช่วยกันผู้ดูแลสั่งพลาดได้ แต่กันผู้ใช้ในกลุ่ม `docker` ไม่ได้ เพราะ daemon แยกผู้ใช้ที่ต่อผ่าน unix socket ไม่ออก และคนที่ได้ root แล้วปิด plugin ได้

- [เอกสาร dockerd](https://docs.docker.com/reference/cli/dockerd/#configuration-reload-behavior) ระบุว่า authorization plugin และ `live-restore` โหลดใหม่ได้ด้วย `sudo systemctl reload docker` ไม่ต้อง restart daemon ควรลองบนเครื่องทดสอบก่อน
- ถ้าจะทำ deny-list อย่างน้อยต้องครอบ bind mount ของ `/`, `/etc`, `/root`, `/boot`, `/proc`, `/sys`, `/dev`, `/var`, `/run` และตัวเลือก `Privileged`, `CapAdd`, `Devices`, `PidMode=host`, `NetworkMode=host`, `UsernsMode=host`
- การ mount `docker.sock` แบบ `ro` ไม่ได้จำกัด API ถ้า reverse proxy อย่าง Traefik ต้องอ่าน label ให้ต่อผ่าน socket proxy ที่เปิดเฉพาะ endpoint แบบอ่าน

## ย้อนกลับ

```bash
sudo systemctl disable --now dockerdev-socket.service
sudo machinectl shell dockerdev@ /usr/bin/dockerd-rootless-setuptool.sh uninstall --force
sudo loginctl disable-linger dockerdev
```

ผู้ใช้กลับไปใช้ context เดิมด้วย `docker context use default` ส่วน image และ volume ยังอยู่ใน `/home/dockerdev/.local/share/docker` จนกว่าจะลบเอง
