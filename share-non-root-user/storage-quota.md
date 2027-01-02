# จำกัดพื้นที่ดิสก์ของผู้ใช้

ตั้งเพดานพื้นที่ให้ผู้ใช้ที่ไม่ใช่ root เพื่อไม่ให้คนเดียวทำดิสก์เต็มทั้งเครื่อง เมื่อใช้ถึงเพดาน คนนั้นจะเขียนไฟล์เพิ่มไม่ได้และเห็น `Disk quota exceeded` ส่วนคนอื่นและ service ยังทำงานต่อ

ทำด้วยบัญชีผู้ดูแลที่มี sudo หลัง[สร้างบัญชี](README.md#1-สร้างบัญชี)แล้ว

ถ้าเครื่องเป็น host ของ VM เช่น KVM, Cockpit หรือ Proxmox ให้เริ่มที่ [storage-vm.md](storage-vm.md)

## หลักการ

- quota คิดแยกตาม filesystem (ZFS คิดแยกตาม dataset) ตั้งที่ `/home` แล้วไม่มีผลกับ `/workspace` หรือ `/tmp` ต้องตั้งให้ครบทุกที่ที่ผู้ใช้เขียนได้
- พื้นที่คิดกับ**เจ้าของไฟล์** ตามที่ `ls -l` แสดง ใน `/workspace` จึงคิดกับคนที่สร้างไฟล์ แม้คนอื่นจะเป็นคนเขียนเพิ่ม
- ไฟล์ที่สร้างผ่าน Docker กลางไม่นับเป็นของผู้ใช้ ต้อง[จำกัดแยก](#4-จำกัด-docker-กลาง)
- quota ไม่มีผลกับ root รวมถึง service ที่รันเป็น root และ rootful Docker

## 1. สำรวจก่อนตั้ง

ดูว่าแต่ละที่อยู่บน filesystem ไหน

```bash
for p in / /home /workspace /tmp /var/tmp; do findmnt -n -o TARGET,SOURCE,FSTYPE -T "$p"; done
df -hT / /home /workspace
```

| FSTYPE | ทำตาม |
|---|---|
| `zfs` | [ZFS](#zfs) |
| `ext4` | [ext4](#ext4) |
| `xfs` | [XFS](#xfs) |
| `tmpfs` | ข้ามได้ เพราะใช้ RAM ไม่ใช่ดิสก์ |

เครื่องเดียวอาจต้องทำหลายหัวข้อ เช่น `/home` เป็น ZFS แต่ `/tmp` อยู่บน `/` ที่เป็น ext4

จากนั้นดูว่าแต่ละคนใช้อยู่เท่าไร **ถ้าตั้งเพดานต่ำกว่าที่ใช้อยู่ คนนั้นจะเขียนไฟล์ไม่ได้ทันที** แต่ไฟล์เดิมไม่หาย

```bash
sudo du -xsh /home/* | sort -h
```

กำหนดเพดานโดยเหลือที่ว่างให้ระบบด้วย ตัวอย่างในคู่มือนี้

| ที่ | ต่อคน | ทั้งก้อน |
|---|---|---|
| `/home` | 200G | 2T |
| `/workspace` | 300G | 2T |
| `/` (รวม `/tmp`, `/var/tmp`) | 20G | - |

ถ้าหลายที่ในข้อ 1 มี SOURCE เดียวกัน เช่น `/home`, `/workspace` และ `/tmp` อยู่บน `/` ทั้งหมด แต่ละคนจะมีเพดานเดียวรวมทุกที่ ให้ตั้งครั้งเดียวด้วยค่ารวม เช่น 500G **อย่าใช้ 20G ตามตาราง**

ช่อง "ทั้งก้อน" ใช้ได้กับ ZFS เท่านั้น บน ext4 และ XFS ให้คุมผลรวมเพดานของทุกคนไม่ให้เกินขนาดดิสก์ และเหลือที่ว่างไว้ให้ระบบ

## 2. ตั้ง quota

### ZFS

ไม่ต้อง reboot หรือ remount แทน `tank/home` และ `tank/workspace` ด้วยชื่อ dataset จากข้อ 1

```bash
sudo zfs userspace tank/home                  # ยอดที่ใช้อยู่จริง
sudo zfs userspace tank/workspace

for u in alice bob carol; do
  sudo zfs set userquota@"$u"=200G tank/home
  sudo zfs set userquota@"$u"=300G tank/workspace
done
```

ผู้ใช้ที่ไม่ได้ตั้งจะใช้ได้ไม่จำกัด จึงต้องตั้งทุกครั้งที่เพิ่มคน

ทุก dataset ใน pool ใช้ที่ว่างร่วมกัน ให้ตั้งเพดานของทั้ง dataset ด้วย เผื่อเพดานรายคนรวมกันแล้วเกินดิสก์

```bash
sudo zfs set quota=2T tank/home
sudo zfs set quota=2T tank/workspace
```

`quota` นับ snapshot และ dataset ย่อยด้วย แต่ `userquota@` ไม่นับ snapshot

### ext4

```bash
sudo apt install quota        # Debian / Ubuntu
sudo dnf install quota        # RHEL / Rocky / Alma

sudo modprobe quota_v2 && echo module ok
```

**ต้องได้ `module ok` ก่อนไปต่อ** ถ้าไม่มี module นี้ partition ที่เปิด quota ด้วย `tune2fs` จะ mount ไม่ขึ้น ส่วน `/` จะเปิด quota ไม่ได้

Ubuntu ที่ลงจาก cloud image มักไม่มี module นี้ ให้ลง `linux-modules-extra-$(uname -r)` แล้วลอง `modprobe` ใหม่

kernel รุ่นต่อไปต้องมี module นี้ด้วย ไม่อย่างนั้น quota จะหายหรือ mount ไม่ขึ้นหลังอัปเดต ถ้า `uname -r` ลงท้ายด้วย `-generic` ให้ลง `linux-image-generic` ซึ่งดึง module มาให้ทุกรุ่น ถ้าเป็น kernel ของ cloud เช่น `-aws` หรือ `-azure` ให้หาแพ็กเกจของรุ่นนั้น เช่น `apt-cache policy linux-modules-extra-aws`

#### partition ที่ unmount ได้

แทน `/dev/vg0/data` และ `/data` ด้วยของจริง และสำรองข้อมูลก่อน

เพิ่ม `usrquota` ในบรรทัดของ `/data` ใน `/etc/fstab` ถ้าไม่ใส่ ระบบจะนับยอดแต่**ไม่บังคับเพดาน**

```text
/dev/vg0/data  /data  ext4  defaults,usrquota  0  2
```

```bash
sudo umount /data
sudo e2fsck -f /dev/vg0/data
sudo tune2fs -O quota /dev/vg0/data
sudo systemctl daemon-reload
sudo mount /data
sudo quotaon -p /data                         # user quota ต้องเป็น on
```

#### `/` ที่ unmount ไม่ได้

ใช้ไฟล์ quota แทน สำรอง `/etc/fstab` แล้วเพิ่ม option ในบรรทัดของ `/` ต่อจาก option เดิม

```bash
sudo cp -a /etc/fstab /etc/fstab.before-quota
sudoedit /etc/fstab
```

```text
UUID=...  /  ext4  defaults,usrjquota=aquota.user,jqfmt=vfsv1  0  1
```

ทำต่อในช่วงที่มีคนใช้เครื่องน้อย เพราะไฟล์ที่เปลี่ยนระหว่าง `quotacheck` อาจทำให้ยอดคลาดเคลื่อน

```bash
sudo findmnt --verify                         # ต้องไม่มี error ก่อนไปต่อ
sudo systemctl daemon-reload
sudo mount -o remount /
sudo quotacheck -cum /
sudo quotaon -v /                             # ต้องขึ้น user quotas turned on
```

`quotaon` จะเตือนว่าไฟล์ quota แบบนี้ deprecated แต่ยังใช้งานได้

#### ตั้งเพดาน

ค่าทั้งสี่คือ พื้นที่ soft, พื้นที่ hard, จำนวนไฟล์ soft, จำนวนไฟล์ hard โดย `0` คือไม่จำกัด

```bash
for u in alice bob carol; do
  sudo setquota -u "$u" 18G 20G 0 0 /
done
sudo repquota -s /
```

เปลี่ยน `/` เป็น `/data` ถ้าตั้งที่ partition แยก ใช้เกิน soft ได้ชั่วคราว (ค่าเริ่มต้น 7 วัน) แต่เกิน hard ไม่ได้เลย

### XFS

XFS เปิด quota ได้เฉพาะตอน mount ใหม่ ใช้ `mount -o remount` ไม่ได้ ใส่ `uquota` ใน `/etc/fstab` แล้ว unmount และ mount ใหม่

```text
UUID=...  /home  xfs  defaults,uquota  0  0
```

ถ้าเป็น `/` ต้องส่งผ่าน kernel แล้ว reboot (RHEL / Rocky / Alma)

```bash
sudo grubby --update-kernel=ALL --args="rootflags=uquota"
```

ถ้ามี `rootflags=` อยู่แล้ว ให้รวมเป็นค่าเดียว เช่น `rootflags=noatime,uquota` ดูค่าเดิมด้วย `cat /proc/cmdline`

ลงแพ็กเกจ `quota` ตามหัวข้อ [ext4](#ext4) ด้วย เพื่อให้ผู้ใช้ดูยอดของตัวเองด้วย `quota -s` ได้ ไม่ต้องตรวจ module `quota_v2`

```bash
sudo xfs_quota -x -c 'state -u' /home         # Accounting และ Enforcement ต้องเป็น ON
for u in alice bob carol; do
  sudo xfs_quota -x -c "limit -u bsoft=180g bhard=200g $u" /home
done
sudo xfs_quota -x -c 'report -h' /home
```

`limit -d` ตั้งค่าเริ่มต้นให้ทุกคนได้ แต่จะมีผลกับบัญชี service และ subuid ของ container ด้วย จึงควรตั้งรายคน

## 3. เมื่อเพิ่ม แก้ หรือลบผู้ใช้

| งาน | ZFS | ext4 | XFS |
|---|---|---|---|
| ตั้งหรือเปลี่ยน | `zfs set userquota@alice=300G tank/home` | `setquota -u alice 27G 30G 0 0 /` | `xfs_quota -x -c 'limit -u bsoft=270g bhard=300g alice' /home` |
| ยกเลิก | `zfs set userquota@alice=none tank/home` | `setquota -u alice 0 0 0 0 /` | `xfs_quota -x -c 'limit -u bsoft=0 bhard=0 alice' /home` |
| ดูทุกคน | `zfs userspace tank/home` | `repquota -s /` | `xfs_quota -x -c 'report -h' /home` |
| ผู้ใช้ดูของตัวเอง | `zfs get userused@alice,userquota@alice tank/home` | `quota -s` | `quota -s` |

ทุกคำสั่งต้องใช้ sudo ยกเว้นแถวสุดท้าย

ยกเลิก quota ก่อน `userdel` เสมอ เพราะเพดานผูกกับ UID ถ้า UID ถูกใช้ซ้ำ คนใหม่จะได้เพดานเดิมไปด้วย

## 4. จำกัด Docker กลาง

ใน [Docker กลาง](docker/docker-share-workspace.md) image, volume และไฟล์จาก container เป็นของ `dockerdev` หรือ subuid ของบัญชีนี้ ผู้ใช้จึงสั่ง container เขียนไฟล์จนดิสก์เต็มได้แม้มี quota ของตัวเอง และการตั้ง `userquota@dockerdev` อย่างเดียวก็ไม่พอ เพราะไม่นับไฟล์ของ subuid

ให้จำกัดทั้ง `/home/dockerdev` โดยแยกเป็น filesystem ของตัวเอง

- **ext4 / XFS** สร้าง LV แยกตามขนาดที่ยอมให้ใช้ แล้ว mount ที่ `/home/dockerdev`
- **ZFS** สร้าง dataset ย่อยที่มี `quota`

ตัวอย่าง ZFS เมื่อมีบัญชี `dockerdev` แล้ว ระหว่างทำ container ทั้งหมดจะหยุด

```bash
sudo systemctl stop dockerdev-socket.service
sudo loginctl disable-linger dockerdev
sudo loginctl terminate-user dockerdev
pgrep -u dockerdev                            # ต้องไม่มีผลลัพธ์ก่อนไปต่อ

sudo mv /home/dockerdev /home/dockerdev.old
sudo zfs create -o quota=300G tank/home/dockerdev
sudo rsync -aHAX --numeric-ids /home/dockerdev.old/ /home/dockerdev/

sudo loginctl enable-linger dockerdev
sudo systemctl start dockerdev-socket.service
```

ตรวจว่า container และ volume อยู่ครบก่อนลบ `/home/dockerdev.old`

container ที่เขียนลง `/workspace` ยังเขียนในนาม `dockerdev` ให้ตั้งเพดานที่นั่นด้วย

```bash
sudo zfs set userquota@dockerdev=300G tank/workspace
```

container ยัง mount `/tmp` ของเครื่องแล้วเขียนได้ ให้ตั้งเพดานของ `dockerdev` บน filesystem ของ `/tmp` ด้วย เช่น `sudo setquota -u dockerdev 18G 20G 0 0 /` วิธีนี้ยังไม่ครอบ subuid ถ้าต้องปิดให้ครบ ให้แยก `/tmp` และ `/var/tmp` เป็น filesystem ที่จำกัดขนาด

ผู้ใช้ที่มี rootless Docker ของตัวเองมี subuid แบบเดียวกัน ถ้าต้องจำกัดให้ครบ ให้แยก filesystem ให้ home ของคนนั้นด้วยวิธีเดียวกัน

## 5. ตรวจผล

ลดเพดานของผู้ใช้ทดสอบให้สูงกว่าที่ใช้อยู่เล็กน้อย แล้วเขียนไฟล์ในนามผู้ใช้นั้นจนเกิน ตัวอย่างนี้เป็น ZFS และสมมติว่าบัญชีทดสอบใช้พื้นที่ไม่ถึง 100M ถ้าเป็น ext4 หรือ XFS ให้เปลี่ยนบรรทัดแรกและบรรทัดสุดท้ายเป็นคำสั่งตั้งเพดานใน[ตารางข้อ 3](#3-เมื่อเพิ่ม-แก้-หรือลบผู้ใช้)

```bash
sudo zfs set userquota@alice=100M tank/home

sudo -u alice sh -c '
for i in 1 2 3 4 5; do
  dd if=/dev/urandom of="$HOME/.quota-test.$i" bs=1M count=50 conv=fsync status=none || break
  sleep 6
done'

sudo -u alice sh -c 'rm -f "$HOME"/.quota-test.*'
sudo zfs set userquota@alice=200G tank/home   # คืนค่าจริง
```

ใช้ `/dev/urandom` เพราะ ZFS บีบอัดไฟล์ที่มีแต่ศูนย์จนแทบไม่กินที่ ส่วน `sleep` เผื่อให้ ZFS ซึ่งอาจบังคับเพดานช้าไปหลายวินาที

| ตรวจ | ผลที่ต้องได้ |
|---|---|
| เขียนจนเกินเพดาน | `Disk quota exceeded` |
| ผู้ใช้คนอื่นเขียนไฟล์ในช่วงเดียวกัน | เขียนได้ปกติ |
| ทำซ้ำกับ `/workspace`, `/tmp` และ `/var/tmp` | `Disk quota exceeded` ทุกที่ |
| ดูยอดทุกคนตามตารางข้อ 3 | ผู้ใช้ทั่วไปทุกคนมีเพดาน |
| reboot แล้วดูอีกครั้ง (ext4 ใช้ `sudo quotaon -p /`) | quota ยังเปิดอยู่ |

## แก้ปัญหา

| อาการ | วิธีแก้ |
|---|---|
| ผู้ใช้ login ได้แต่โปรแกรมพังหรือบันทึกไม่ได้ | เพดานเต็ม ดูยอดตามข้อ 3 แล้วให้เจ้าตัวลบไฟล์ หรือเพิ่มเพดาน |
| `df` ยังเห็นที่ว่างเยอะแต่เขียนไม่ได้ | ปกติ เพราะ `df` แสดงทั้ง filesystem ไม่ใช่เพดานรายคน |
| `quotaon` หรือ `mount` ขึ้น `No such process` | kernel ไม่มี module `quota_v2` ดูต้นหัวข้อ [ext4](#ext4) |
| `repquota` แสดงยอดเกิน hard แต่ยังเขียนได้ | ext4 ขาด `usrquota` ใน `/etc/fstab` |
| ดิสก์ยังเต็มทั้งที่ทุกคนมีเพดาน | ดูไฟล์ของ root, log, rootful Docker และ snapshot (`zfs list -o space`) |

หาว่าอะไรกินที่ใน home

```bash
du -xh --max-depth=2 ~ 2>/dev/null | sort -h | tail -20
```

ตัวที่พบบ่อยคือ `~/.cache`, `~/.npm`, `~/.gradle` และ `node_modules`

## ย้อนกลับ

ยกเลิกเพดานรายคนตามข้อ 3 แล้วปิดที่ filesystem

- **ZFS** `sudo zfs set quota=none tank/home` และ dataset อื่นที่ตั้งไว้
- **ext4 ที่ใช้ `tune2fs`** unmount แล้วรัน `sudo tune2fs -O ^quota /dev/vg0/data` และเอา `usrquota` ออกจาก `/etc/fstab`
- **ext4 ที่ `/`** `sudo quotaoff /` คืน `/etc/fstab` จาก `/etc/fstab.before-quota` แล้ว reboot จากนั้นลบ `/aquota.user`
- **XFS** เอา `uquota` ออกจาก `/etc/fstab` หรือ `rootflags=` แล้ว mount ใหม่หรือ reboot

คู่มือนี้ไม่ครอบคลุม Btrfs

อ้างอิง: [zfsprops](https://openzfs.github.io/openzfs-docs/man/master/7/zfsprops.7.html), `man setquota`, `man tune2fs`, `man xfs_quota`
