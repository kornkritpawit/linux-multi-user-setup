# ตั้งบัญชีผู้ดูแล: sudo ไม่ถามรหัส และ Docker ไม่ต้องพิมพ์ sudo

> **สำหรับผู้ดูแลที่มี root อยู่แล้วเท่านั้น** ทั้งสองข้อทำให้ทุกโปรแกรมที่รันในบัญชีนี้ รวมถึง AI agent เป็น root ได้โดยไม่ถามรหัส ผู้ใช้ทั่วไปให้ใช้ [Docker ร่วมกันแบบ rootless](../share-non-root-user/docker/docker-share-workspace.md) แทน

เหมาะกับเครื่องพัฒนา, VM หรือเครื่องทดสอบ ไม่แนะนำบน production

เรียบเรียงจาก [linux-tutorials](https://github.com/utarn/linux-tutorials) ของอาจารย์อุทาน

| เรื่อง | ต้นฉบับ |
|---|---|
| sudo ไม่ถามรหัส | [01_LINUX.md](https://github.com/utarn/linux-tutorials/blob/main/manual/day_1/01_LINUX.md) ข้อ 6 |
| กลุ่ม `docker` และ `newgrp` | [07_DOCKER.md](https://github.com/utarn/linux-tutorials/blob/main/manual/day_1/07_DOCKER.md) |

รันทุกคำสั่งในบัญชีผู้ดูแลเอง ไม่ใช่ใน shell ของ root เพราะคำสั่งใช้ `$USER` และเปิด session ค้างไว้อีกหน้าต่างระหว่างแก้ sudo

## 1. sudo ไม่ถามรหัส

```bash
tmp=$(mktemp)
echo "$USER ALL=(ALL) NOPASSWD: ALL" > "$tmp"
sudo visudo -cf "$tmp" && sudo install -o root -g root -m 440 "$tmp" "/etc/sudoers.d/${USER//./_}-nopasswd"
rm -f "$tmp"
```

ตรวจผล

```bash
sudo -k; sudo -n true && echo "sudo ok"
sudo visudo -c
```

ต้องขึ้น `sudo ok` และ `visudo -c` ต้องไม่แจ้ง error

ถ้าเคยทำตามต้นฉบับมาก่อน จะมีไฟล์เก่าชื่อ `/etc/sudoers.d/$USER` ค้างอยู่ ให้ลบหลังขึ้น `sudo ok` แล้ว ไม่อย่างนั้น `visudo -c` จะแจ้ง `bad permissions` และการย้อนกลับจะไม่มีผล

```bash
sudo cat "/etc/sudoers.d/$USER"     # ต้องมีแค่บรรทัด NOPASSWD ของตัวเอง
sudo rm "/etc/sudoers.d/$USER"
```

ต่างจากต้นฉบับสามจุด

- ตรวจด้วย `visudo -cf` ก่อนวางไฟล์ เพราะไฟล์ที่ผิดอาจทำให้ใช้ sudo ไม่ได้
- ตั้ง mode `0440` เพราะ `sudo tee` ได้ไฟล์ `0644` ซึ่ง `visudo -c` จะแจ้ง `bad permissions`
- ตรวจด้วย `sudo -n true` แทน `sudo -v` เพราะ `sudo -v` ยังถามรหัสถ้าบัญชีอยู่ในกลุ่ม `sudo` หรือ `wheel` ด้วย แม้ตั้งค่าถูกแล้ว

`${USER//./_}` เปลี่ยนจุดในชื่อเป็น `_` เพราะ sudo จะข้ามไฟล์ที่ชื่อมีจุดโดยไม่แจ้ง

## 2. ใช้ Docker โดยไม่ต้องพิมพ์ sudo

ถ้ายังไม่มี Docker ให้ติดตั้งตาม [Docker Engine](../share-non-root-user/docker/docker-share-workspace.md#0-docker-engine) ก่อน แล้วเปิด daemon และเพิ่มตัวเองเข้ากลุ่ม

```bash
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"
```

ใช้ใน shell นี้ได้ทันทีโดยไม่ต้อง logout

```bash
newgrp docker
```

ตรวจผล

```bash
id -nG | grep -w docker
docker run --rm hello-world
```

ข้อควรรู้ของ `newgrp`

- มีผลเฉพาะ shell นั้น หน้าต่างอื่น, tmux, VS Code Server และ service ของผู้ใช้ต้อง login หรือเริ่มใหม่
- เปิด shell ใหม่ซ้อนขึ้นมา พิมพ์ `exit` เพื่อกลับ shell เดิม
- กลุ่มหลักใน shell นั้นกลายเป็น `docker` ไฟล์ที่สร้างใหม่จึงเป็นของกลุ่ม `docker` ถ้าจะทำงานต่อยาว ๆ ให้ login ใหม่แทน
- อย่าใส่ในสคริปต์ เพราะคำสั่งถัดไปจะไม่รันใน shell ใหม่ ให้ใช้ `sg docker -c 'docker ps'`

## ย้อนกลับ

ก่อนเลิกใช้ sudo แบบไม่ถามรหัส ตรวจว่าบัญชีมีรหัสผ่านและยังมีสิทธิ์ sudo จากกลุ่ม ไม่อย่างนั้นจะใช้ sudo ไม่ได้อีก

```bash
sudo passwd -S "$USER"              # ช่องที่สองต้องเป็น P หรือ PS ถ้าไม่ใช่ให้ตั้งด้วย sudo passwd "$USER"
id -nG | grep -wE 'sudo|wheel'      # ต้องมีอย่างน้อยหนึ่งกลุ่ม
```

```bash
sudo gpasswd -d "$USER" docker      # มีผลเมื่อ login ใหม่
sudo rm "/etc/sudoers.d/${USER//./_}-nopasswd"
```
