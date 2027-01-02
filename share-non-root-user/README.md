# เพิ่มผู้ใช้ทั่วไปบนเครื่องที่ใช้ร่วมกัน

ทำตามลำดับด้วยบัญชีผู้ดูแลที่มี sudo ผู้ใช้ใหม่จะ login ด้วย SSH key ของตัวเอง ทำงานใน `/workspace` ร่วมกับทีม และไม่มีสิทธิ์ root

| เรื่อง | คู่มือ |
|---|---|
| เปิดเว็บผ่าน nginx และออก cert | [nginx/](nginx/README.md) |
| ใช้ Docker ร่วมกันแบบ rootless | [docker/](docker/docker-share-workspace.md) |
| แบ่งกลุ่มว่าใครใช้ path ไหนได้ | [path-access.md](path-access.md) |
| จำกัดพื้นที่ดิสก์ กันดิสก์เต็ม | [storage-quota.md](storage-quota.md) |
| จำกัดพื้นที่เมื่อใช้ VM (KVM, Cockpit, Proxmox) | [storage-vm.md](storage-vm.md) |

## สิทธิ์ที่เท่ากับ root

อย่าให้สิ่งเหล่านี้กับผู้ใช้ทั่วไป แม้จะดูเหมือนสิทธิ์จำกัด

- กลุ่ม `sudo`, `wheel`, `docker`, `lxd`, `libvirt`, `disk`
- สิทธิ์เขียน config ของ nginx, systemd unit, cron หรือสคริปต์ที่ root รัน
- sudoers ที่อนุญาตคำสั่งซึ่งรันโปรแกรมอื่นต่อได้ เช่น `certbot`, `find`, `vim`, `less`, `tar`
- สิทธิ์ใช้บัญชีอื่นที่มี sudo เช่น `sudo -u ADMIN` หรือ SSH key ของผู้ดูแล

## 1. สร้างบัญชี

```bash
NEW_USER=alice
sudo useradd -m -s /bin/bash "$NEW_USER"
sudo chmod 700 "/home/$NEW_USER"
```

ตั้ง `chmod 700` เองเสมอ เพราะค่าเริ่มต้น (`HOME_MODE` ใน `/etc/login.defs`) ต่างกันในแต่ละ distro เช่น Ubuntu 24.04 เป็น `0750`

บัญชีใหม่ยังไม่มีรหัสผ่านและใช้ SSH key เข้าได้เลย ถ้าจำเป็นต้องมีรหัสผ่าน ให้ใช้ `sudo passwd "$NEW_USER"` และบังคับเปลี่ยนครั้งแรกด้วย `sudo chage -d 0 "$NEW_USER"`

ถ้าเครื่องตั้ง quota ไว้ ให้[กำหนดเพดานดิสก์](storage-quota.md#3-เมื่อเพิ่ม-แก้-หรือลบผู้ใช้)ของบัญชีใหม่ด้วย

## 2. SSH key

ให้ผู้ใช้สร้าง key บนเครื่องของตัวเองด้วย `ssh-keygen -t ed25519` แล้วส่งเฉพาะไฟล์ `.pub` มา **อย่าคัดลอก `authorized_keys` ของผู้ดูแล** เพราะจะทำให้ key ของผู้ดูแลเข้าบัญชีนี้ได้ ส่วนเจ้าของบัญชีกลับเข้าไม่ได้

```bash
ssh-keygen -lf alice.pub          # ต้องเป็น public key ที่ถูกต้อง
sudo install -d -o "$NEW_USER" -g "$NEW_USER" -m 700 "/home/$NEW_USER/.ssh"
sudo install -o "$NEW_USER" -g "$NEW_USER" -m 600 alice.pub "/home/$NEW_USER/.ssh/authorized_keys"
command -v restorecon >/dev/null && sudo restorecon -R "/home/$NEW_USER/.ssh"    # SELinux
```

ตรวจว่า sshd ไม่ได้จำกัดผู้ใช้ไว้ ถ้ามี `allowusers` หรือ `allowgroups` ต้องเพิ่มผู้ใช้นี้ด้วย

```bash
sudo sshd -T | grep -Ei '^(allow|deny)(users|groups)'
```

## 3. โฟลเดอร์ทำงานร่วม `/workspace`

ให้สิทธิ์ผ่านกลุ่มเดียว ไม่ต้องไล่ใส่ ACL รายคนทุกครั้งที่มีผู้ใช้ใหม่

ถ้าแต่ละทีมต้องเข้าได้คนละโฟลเดอร์ ให้ใช้ [path-access.md](path-access.md) แทนหัวข้อนี้

ต้องมีคำสั่ง `setfacl` (แพ็กเกจ `acl`) filesystem ext4 และ XFS ใช้ได้เลย ส่วน ZFS ต้องตั้ง `acltype=posixacl` ที่ dataset ก่อน

### ยังไม่มี `/workspace`

```bash
sudo groupadd -f workspace
sudo install -d -o root -g workspace -m 2770 /workspace
sudo setfacl -m g:workspace:rwx,d:g:workspace:rwx,d:o::--- /workspace
```

- setgid (`2` ใน `2770`) ทำให้ไฟล์ใหม่เป็นของกลุ่ม `workspace`
- default ACL ทำให้กลุ่มเขียนไฟล์ใหม่ได้ ไม่ว่า umask ของผู้สร้างจะเป็นอะไร

### มี `/workspace` และไฟล์อยู่แล้ว

ตรวจสองเรื่องก่อนเปลี่ยนสิทธิ์

- ไม่มีความลับที่ไม่ควรให้ทั้งกลุ่มอ่าน เช่น `.env` หรือ private key
- service ที่อ่าน `/workspace` ด้วยบัญชีอื่น เช่น `www-data` หรือ `postgres` ต้องได้ ACL ของตัวเองก่อน เพราะขั้นสุดท้ายจะปิดสิทธิ์ของคนนอกกลุ่ม

```bash
# สำรองก่อนทุกอย่าง เก็บทั้งเจ้าของ mode และ ACL
sudo getfacl -R -p /workspace | sudo tee /root/workspace-acl.backup >/dev/null

sudo groupadd -f workspace
sudo chgrp -R workspace /workspace
sudo setfacl -R -m g:workspace:rwX /workspace
sudo setfacl -R -d -m g:workspace:rwx,o::--- /workspace
sudo find /workspace -type d -exec chmod g+s {} +
sudo chmod o-rwx /workspace
```

ย้อนกลับด้วย `sudo setfacl --restore=/root/workspace-acl.backup`

### เพิ่มผู้ใช้

```bash
sudo usermod -aG workspace "$NEW_USER"       # มีผลเมื่อ login ใหม่
```

### ข้อควรรู้

- `mv` และ `cp -p` เก็บสิทธิ์เดิมของไฟล์ ไม่รับ default ACL ถ้าเพื่อนแก้ไฟล์ไม่ได้ ให้ใช้ `setfacl -R -m g:workspace:rwX PATH` กับไฟล์นั้น
- สมาชิกทุกคนอ่าน แก้ และลบไฟล์ของกันได้ งานส่วนตัวและความลับให้เก็บใน home
- สคริปต์, git hook หรือ virtualenv ใน `/workspace` ถูกคนอื่นแก้ได้ อย่าให้ root หรือ cron ของ root รันไฟล์จากที่นี่
- ถ้า git แจ้ง `dubious ownership` ให้เจ้าตัวรัน `git config --global --add safe.directory /workspace/PROJECT` เฉพาะ repo ที่เชื่อถือ

## 4. Claude Code

ให้ผู้ใช้ติดตั้งและ login เองในบัญชีของตัวเอง เครื่องมืออื่น เช่น Node.js, Python และ Rust ดูที่ [dev-tool](../dev-tool/README.md)

```bash
curl -fsSL https://claude.ai/install.sh | bash
claude --version
```

ถ้าขึ้น `command not found` ให้เปิด shell ใหม่ หรือเพิ่ม `export PATH="$HOME/.local/bin:$PATH"` ใน `~/.bashrc`

**อย่าคัดลอก `~/.claude` ของผู้ดูแลไปให้** ใน `settings.json` อาจมี token ซึ่งผู้รับจะอ่านและใช้ในนามผู้ดูแลได้ และ plugin อาจอ้าง path ใน home ของคนเดิม

- ถ้าใช้ gateway ให้ออก token แยกรายคน เพื่อถอนทีละคนได้และรู้ว่าใครใช้
- ค่าที่ต้องการบังคับใช้ทั้งเครื่องและไม่ใช่ความลับ ใส่ใน `/etc/claude-code/managed-settings.json` ([เอกสาร](https://code.claude.com/docs/en/managed-settings))

## 5. ตรวจผล

```bash
id "$NEW_USER"
sudo -l -U "$NEW_USER"
sudo -u "$NEW_USER" sh -c 'touch /workspace/.t && rm /workspace/.t && echo workspace ok'
sudo -u "$NEW_USER" ls /root
```

| ตรวจ | ผลที่ต้องได้ |
|---|---|
| `id` | มี `workspace` และไม่มีกลุ่มที่เท่ากับ root |
| `sudo -l -U` | ไม่ได้รับอนุญาต หรือมีเฉพาะที่ตั้งใจให้ |
| เขียน `/workspace` | `workspace ok` |
| `ls /root` และ home ของคนอื่น | `Permission denied` |

สุดท้ายให้ผู้ใช้ลอง SSH จากเครื่องตัวเองจริง การทดสอบด้วย `sudo -u` ไม่ได้ตรวจ key หรือ sshd
