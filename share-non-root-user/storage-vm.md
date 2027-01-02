# จำกัดพื้นที่ดิสก์เมื่อใช้ VM (KVM / Cockpit / Proxmox)

ใช้กับเครื่องใหม่ที่จะให้ผู้ใช้ทำงานใน VM แทนการ login ที่ host ถ้าทุกคนใช้เครื่องจริงร่วมกัน ให้ทำตาม [storage-quota.md](storage-quota.md)

ขนาดดิสก์ของ VM เป็นเพดานในตัว ผู้ใช้เขียนจนเต็มก็เต็มแค่ VM นั้น แม้จะเป็น root ใน VM **แต่กันได้จริงเมื่อ host มีที่พอสำหรับดิสก์ทุกลูก** ถ้าสัญญาไว้เกินของจริง (thin provisioning) แล้ว storage เต็ม VM ทุกตัวบน storage นั้นจะเขียนไม่ได้พร้อมกัน และข้อมูลอาจเสียหาย

## 1. เลือกรูปแบบ

| รูปแบบ | เพดานมาจาก | ต้องตั้ง quota ใน VM | เหมาะกับ |
|---|---|---|---|
| **A. VM ละคน** | ขนาดดิสก์ของ VM | ไม่ต้อง | คนที่ต้องใช้ sudo หรือ Docker เต็มรูปแบบ |
| **B. VM เดียวใช้หลายคน** | ดิสก์ของ VM และ quota รายคน | ต้อง | ทีมที่ใช้ `/workspace` ร่วมกัน |

แบบ A ให้ sudo ใน VM ได้ เพราะ root ใน VM ไม่ใช่ root ของ host แต่ใช้ RAM และดิสก์มากกว่า ใช้สองแบบปนกันบน host เดียวได้

เลือกตัวจัดการ VM

- **Proxmox** เมื่อผู้ใช้ต้องเปิด ปิด หรือดู console ของ VM เอง เพราะให้สิทธิ์แยกราย VM ได้
- **KVM / Cockpit** เมื่อผู้ดูแลจัดการ VM ให้ทั้งหมด และผู้ใช้แค่ SSH เข้า VM

## 2. กฎของ host

- **ผู้ใช้ทั่วไปไม่ต้องมีบัญชี Linux บน host** ให้ SSH เข้า VM โดยตรง
- **สมาชิกกลุ่ม `libvirt` เท่ากับ root ของ host** เพราะสั่ง libvirt อ่านและเขียนไฟล์ของ host ได้ อย่าให้กลุ่มนี้หรือ sudo เพียงเพื่อให้ใครใช้หน้า VM ใน Cockpit
- เก็บดิสก์ VM บน filesystem หรือ dataset แยกจาก `/` ของ host เพื่อให้ host ยังทำงานได้เมื่อที่เก็บ VM เต็ม
- ให้ผลรวมขนาดดิสก์ของ VM ทุกตัวไม่เกินราว 80% ของที่เก็บ ส่วนที่เหลือเผื่อ snapshot
- snapshot กินที่เพิ่มนอกเหนือจากขนาดดิสก์ของ VM ให้ลบเมื่อไม่ใช้ และเก็บ backup ไว้คนละที่เก็บ
- อย่า mount โฟลเดอร์ของ host เข้า VM (virtiofs, 9p) ให้ผู้ใช้ทั่วไป เพราะข้อมูลจะไม่อยู่ใต้เพดานดิสก์ของ VM

## 3. สร้างดิสก์

ตัวอย่างใช้ VM `alice-vm` (Proxmox ใช้ VMID `101`) แยกดิสก์ข้อมูลจากดิสก์ระบบ เพื่อขยายหรือย้ายทีหลังได้ง่าย

### KVM / libvirt / Cockpit

ทำบน host ด้วยบัญชีผู้ดูแล โดย mount ที่เก็บแยกไว้ที่ `/srv/vm` แล้ว

```bash
findmnt /srv/vm                               # ต้องมีผลลัพธ์ ถ้าไม่มีแปลว่ายังอยู่บน /
sudo virsh pool-define-as vmdata dir --target /srv/vm
sudo virsh pool-start vmdata
sudo virsh pool-autostart vmdata

sudo virsh vol-create-as vmdata alice-data.raw 200G --format raw --allocation 200G
sudo virsh attach-disk alice-vm /srv/vm/alice-data.raw vdb --subdriver raw --persistent
```

`--allocation` เท่ากับขนาดดิสก์คือจองที่ทันที ถ้า host มีที่ไม่พอ คำสั่งจะล้มตั้งแต่ตอนสร้าง ส่วน qcow2 ปกติไม่จองที่ จึงสร้างเกินขนาดจริงได้โดยไม่มีคำเตือน

- ใน Cockpit ให้เลือก pool `vmdata` ตอนสร้าง VM หรือเพิ่มดิสก์ แล้วตรวจการจองที่ตามข้อ 6 เสมอ
- ถ้า `/srv/vm` เป็น ZFS การจองแบบนี้ไม่รับประกันที่ว่าง ให้ใช้ zvol แทน เช่น `sudo zfs create -V 200G tank/alice-data` (ไม่ใส่ `-s`) แล้ว attach `/dev/zvol/tank/alice-data`

### Proxmox

storage ที่ตัวติดตั้งสร้างให้ (`local-lvm`, `local-zfs`) เป็น thin จึงสร้างดิสก์รวมเกินของจริงได้ ถ้าใช้ ZFS ให้เพิ่ม storage ที่จองที่จริงโดย**ไม่ใส่ `--sparse`**

```bash
zfs create -o quota=2T tank/vmdata
pvesm add zfspool vmdata --pool tank/vmdata --content images,rootdir

qm config 101 | grep scsi                     # เลือกเลขที่ยังว่าง ถ้า scsi1 ถูกใช้แล้วให้เปลี่ยน
qm set 101 --scsi1 vmdata:200                 # ดิสก์ใหม่ 200 GiB
```

ถ้าใช้ LVM-thin ต่อไป ให้คุมผลรวมเองและเฝ้าดูตามข้อ 6

LXC จำกัดขนาดด้วย disk size ได้เช่นกัน แต่ใช้ kernel ร่วมกับ host งานที่ให้ sudo หรือใช้ Docker แนะนำ VM มากกว่า

#### สิทธิ์ใน Proxmox

ให้ผู้ใช้เปิด ปิด และดู console ของ VM ตัวเองได้โดยแก้ขนาดดิสก์ไม่ได้

```bash
pveum user add alice@pve
pveum passwd alice@pve
pveum acl modify /vms/101 --users alice@pve --roles PVEVMUser
pveum user permissions alice@pve
```

**Proxmox ไม่มี quota รายผู้ใช้** คนที่ได้ `Datastore.AllocateSpace` ร่วมกับ `VM.Config.Disk` หรือ `VM.Allocate` เช่น role `PVEVMAdmin` คู่กับ `PVEDatastoreUser` สร้างดิสก์ได้จน storage เต็ม ถ้าต้องให้ทีมสร้าง VM เอง ให้แยก dataset ที่มี `quota` และ storage ของทีมนั้น แล้วให้สิทธิ์เฉพาะ storage นั้น

## 4. ตั้งค่าใน VM

ดูชื่อดิสก์ใหม่ก่อน ใน KVM มักเป็น `/dev/vdb` ใน Proxmox ที่ใช้ SCSI มักเป็น `/dev/sdb` **`mkfs` ลบทุกอย่างในดิสก์ ต้องเลือกลูกที่ว่างเท่านั้น**

```bash
lsblk -f
```

### แบบ A: VM ละคน

[สร้างบัญชี](README.md#1-สร้างบัญชี) alice ใน VM ก่อน

```bash
sudo mkfs.ext4 -L data /dev/vdb
sudo mkdir -p /data
echo 'LABEL=data  /data  ext4  defaults  0  2' | sudo tee -a /etc/fstab
sudo systemctl daemon-reload && sudo mount /data
sudo chown alice: /data
```

ไม่ต้องตั้ง quota และให้ alice เก็บงานใน `/data`

### แบบ B: VM เดียวใช้หลายคน

ใช้ดิสก์แยกสำหรับ `/home` และ `/workspace` แล้วเปิด quota ตั้งแต่ตอน format ทำบน VM ใหม่ก่อนเพิ่มผู้ใช้ จะไม่ต้องย้ายข้อมูลภายหลัง

ลงแพ็กเกจ `quota` และตรวจ module `quota_v2` ตาม [หัวข้อ ext4](storage-quota.md#ext4) ก่อน VM ที่สร้างจาก cloud image ของ Ubuntu มักไม่มี module นี้

```bash
sudo mkfs.ext4 -O quota -L home /dev/vdb
sudo mount /dev/vdb /mnt
sudo rsync -aHAX /home/ /mnt/
sudo umount /mnt

echo 'LABEL=home  /home  ext4  defaults,usrquota  0  2' | sudo tee -a /etc/fstab
sudo findmnt --verify
sudo systemctl daemon-reload && sudo mount /home
sudo quotaon -p /home                         # user quota ต้องเป็น on
```

ทำแบบเดียวกันกับ `/workspace` ด้วยดิสก์อีกลูก (`LABEL=workspace`) โดย mount ก่อน[ตั้งสิทธิ์ `/workspace`](README.md#3-โฟลเดอร์ทำงานร่วม-workspace) หรือ[แบ่งกลุ่มราย path](path-access.md) จากนั้นเพิ่มผู้ใช้และตั้งเพดาน

```bash
sudo setquota -u alice 45G 50G 0 0 /home
sudo setquota -u alice 90G 100G 0 0 /workspace
```

- `/tmp` และ `/var/tmp` ยังอยู่บนดิสก์ระบบของ VM ถ้าเต็มจะกระทบทุกคนใน VM นี้ แต่ไม่กระทบ host ให้ตั้ง quota ที่ `/` ตาม[คู่มือเดิม](storage-quota.md#ext4)ด้วย
- ถ้าใช้ [Docker กลาง](docker/docker-share-workspace.md) ให้เพิ่มดิสก์อีกลูกแล้ว mount ที่ `/home/dockerdev` ขนาดดิสก์จะเป็นเพดานของ image และ volume ทั้งหมด

## 5. ขยายดิสก์

ขยายที่ host ก่อน แล้วขยาย filesystem ใน VM ทำขณะ VM เปิดอยู่ได้ แต่**ลดขนาดกลับไม่ได้** จึงควรเริ่มจากเล็กแล้วค่อยเพิ่ม และ backup ก่อนขยาย

```bash
# KVM (host): VM ต้องเปิดอยู่ ระบุขนาดรวมใหม่ ห้ามใส่ค่าที่เล็กกว่าเดิม
sudo zfs set volsize=300G tank/alice-data     # เฉพาะดิสก์ที่เป็น zvol ถ้าเป็นไฟล์ raw ข้ามบรรทัดนี้
sudo virsh blockresize alice-vm vdb 300G

# Proxmox (host): เพิ่มอีก 100G
qm disk resize 101 scsi1 +100G
```

```bash
# ใน VM
sudo resize2fs /dev/vdb                       # ext4 ที่ format ทั้งดิสก์ตามข้อ 4
sudo xfs_growfs /data                         # XFS
```

สำหรับไฟล์ raw ใน KVM ส่วนที่ขยายเพิ่มจะยังไม่ถูกจอง ให้ตรวจว่า host มีที่พอตามข้อ 6

## 6. ตรวจผล

ใน VM ให้ทดสอบ quota ตาม [storage-quota.md](storage-quota.md#5-ตรวจผล) (เฉพาะแบบ B) ส่วนบน host ให้ตรวจว่าไม่ได้สัญญาพื้นที่เกินของจริง

| Host | คำสั่ง | ดูอะไร |
|---|---|---|
| KVM | `sudo virsh vol-list vmdata --details` | ผลรวม Capacity ต้องไม่เกินที่เก็บ ถ้า Allocation น้อยกว่า Capacity แปลว่าเป็น thin |
| KVM | `sudo virsh pool-info vmdata` | Available |
| KVM | `sudo virsh domblklist alice-vm` | ทุกดิสก์รวมดิสก์ระบบต้องอยู่ใน `/srv/vm` หรือ zvol ถ้าอยู่ใน `/var/lib/libvirt/images` แปลว่าอาจกินที่ `/` ของ host |
| Proxmox | `pvesm status` | `%` ที่ใช้ของแต่ละ storage |
| Proxmox (LVM-thin) | `lvs -a` | `Data%` และ `Meta%` ถ้าอันใดอันหนึ่งเต็ม VM จะมีปัญหา |
| ZFS | `zfs list -o space -r tank` | AVAIL และที่ snapshot ใช้ (USEDSNAP) |

ตั้งการแจ้งเตือนเมื่อที่เก็บใช้ถึง 80% โดยเฉพาะถ้าใช้ thin

## แก้ปัญหา

| อาการ | วิธีแก้ |
|---|---|
| VM หลายตัวค้างหรือได้ IO error พร้อมกัน | ที่เก็บของ host เต็ม ลบ snapshot ที่ไม่ใช้หรือเพิ่มที่ก่อน แล้วจึงรัน `sudo virsh resume alice-vm` หรือ `qm resume 101` ใน KVM ดูว่าดิสก์ไหนมีปัญหาด้วย `sudo virsh domblkerror alice-vm` |
| ลบไฟล์ใน VM แล้ว host ไม่ได้ที่คืน | ปกติของดิสก์ที่จองเต็ม ถ้าเป็น thin ให้เปิด Discard ที่ดิสก์ แล้วรัน `sudo fstrim -av` ใน VM |
| ขยายดิสก์แล้ว `df` ใน VM เท่าเดิม | ยังไม่ได้ขยาย filesystem ตามข้อ 5 |
| สร้างดิสก์ไม่ได้ `No space left on device` | การจองที่ทำงานถูกต้อง ให้ลดขนาดหรือเพิ่มที่เก็บ |

อ้างอิง: [Proxmox Storage](https://pve.proxmox.com/pve-docs/chapter-pvesm.html), [Proxmox User Management](https://pve.proxmox.com/pve-docs/chapter-pveum.html), [libvirt authentication](https://libvirt.org/auth.html)
