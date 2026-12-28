# ติดตั้ง AltServer และ AltStore บน Windows 10 (สำหรับ iPhone)

คู่มือนี้อ้างอิงเอกสารทางการของ AltStore:

- https://altstore.io/
- https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows
- https://faq.altstore.io/altstore-classic/troubleshooting-guide

AltStore **Classic** ใช้ติดตั้งไฟล์ `.ipa` ที่ไม่ได้มาจาก App Store และเซ็นแอปด้วย Apple ID ของผู้ใช้เอง
ไม่ต้องใช้ใบรับรอง NongHyup หรือ ESign สำหรับแอปนี้

> **ความปลอดภัย:** กรอก Apple ID และรหัสผ่านเฉพาะในหน้าต่างของ AltServer, AltStore หรือ iTunes ทางการเท่านั้น
> ห้ามส่งรหัสผ่านหรือรหัสยืนยัน (2FA) ให้ AI หรือบุคคลอื่น

## สิ่งที่ต้องมี

- Windows 10 (notebook ของผู้ใช้)
- iPhone ที่ปลดล็อกได้ และรหัสผ่านหน้าจอ
- สาย USB สำหรับเชื่อมต่อ iPhone กับคอมพิวเตอร์
- Wi-Fi เดียวกันระหว่างคอมพิวเตอร์กับ iPhone (หรือใช้สาย USB)
- Apple ID ของผู้ใช้เอง หรือบัญชีที่ได้รับอนุญาต (ใช้บัญชีฟรีได้)
- Internet

## ข้อจำกัดของ Apple ID ฟรี (ประกาศทางการของ AltStore)

- แอปที่ติดตั้งด้วย AltStore จะหมดอายุหลัง **7 วัน** ต้อง Refresh ก่อนหมดอายุ
- ใช้งานได้พร้อมกันสูงสุด **3 แอป** ที่ติดตั้งผ่าน AltStore
- ลงทะเบียน App ID ได้สูงสุด **10 App ID ใน 7 วัน**
- AltStore จะ Refresh แอปอัตโนมัติเมื่อ AltServer ทำงานอยู่และเชื่อมต่อกับ iPhone ได้
- ต้องมี AltServer ทำงานอยู่บน Windows เพื่อติดตั้งและ Refresh

## ขั้นที่ 1: ติดตั้ง iTunes

1. ดาวน์โหลดและติดตั้ง iTunes เวอร์ชันล่าสุดจาก **Microsoft Store** ตามหน้าคู่มือทางการ:
   https://apps.microsoft.com/detail/9pb2mz1zmb1s
2. หน้าคู่มือทางการระบุว่า **ไม่ต้องติดตั้ง iCloud** สำหรับการติดตั้ง AltStore Classic บน PC แล้ว
   (ถ้าเจอปัญหาการเข้าสู่ระบบ Apple ID ให้ดูหัวข้อแก้ปัญหาด้านล่าง)

## ขั้นที่ 2: ติดตั้ง AltServer

1. ดาวน์โหลด AltServer สำหรับ Windows:
   https://cdn.altstore.io/file/altstore/altinstaller.zip
2. แตกไฟล์ `AltInstaller.zip`
3. ดับเบิลคลิก `Setup.exe` แล้วติดตั้งตามขั้นตอน
4. พิมพ์ `AltServer` ในช่องค้นหาของ Windows Taskbar แล้วคลิกขวา → **Run as administrator**
5. ถ้า Windows ถามสิทธิ์เครือข่าย ให้เลือก **Allow access** สำหรับ Private networks
6. จะเห็นไอคอน AltServer ที่บริเวณ taskbar (มุมขวา)

## ขั้นที่ 3: เตรียม iPhone และ iTunes

1. เปิด iTunes แล้วเข้าสู่ระบบด้วย Apple ID ของผู้ใช้เอง
2. ต่อ iPhone เข้ากับคอมพิวเตอร์ด้วยสาย USB
3. ปลดล็อก iPhone ถ้ามีข้อความถาม **Trust This Computer?** ให้กด **Trust** แล้วใส่รหัสผ่านหน้าจอ
4. ใน iTunes เลือกอุปกรณ์ iPhone แล้วเปิด **Sync with this iPhone over Wi-Fi**
   (หน้าคู่มือทางการแนะนำขั้นตอนนี้)

## ขั้นที่ 4: ติดตั้ง AltStore ลงบน iPhone

1. คลิกไอคอน AltServer ที่ taskbar
2. เลือก **Install AltStore** → เลือกชื่อ iPhone ของผู้ใช้
3. กรอกอีเมลและรหัสผ่าน Apple ID ในหน้าต่างของ AltServer
   (AltStore ระบุว่าข้อมูลถูกส่งไปยัง Apple เท่านั้น)
4. ถ้ามีรหัสยืนยัน 2FA ให้กรอกในหน้าต่างทางการที่แสดงขึ้นมา
5. รอจนมีข้อความแจ้งว่า AltStore ติดตั้งสำเร็จ (อาจต้องรีสตาร์ท iPhone จึงเห็นไอคอน AltStore)
6. บน iPhone ไปที่ **Settings → General → Profiles & Device Management**
   (หรือ **VPN & Device Management**) → แตะชื่อ Apple ID → **Trust** → **Trust** อีกครั้ง

## ขั้นที่ 5: เปิด Developer Mode (iOS 16 ขึ้นไป)

1. ไปที่ **Settings → Privacy & Security → Developer Mode**
2. เปิด **Developer Mode**
3. รีสตาร์ท iPhone แล้วยืนยันเมื่อเปิดเครื่อง

## ขั้นที่ 6: ตรวจสอบ AltStore และปิดตัวเลือกที่เปลี่ยน Bundle ID

1. เปิดแอป **AltStore** บน iPhone
2. ไปที่แท็บ **Settings** → **Account** เพื่อตรวจว่าเข้าสู่ระบบด้วย Apple ID แล้ว
3. ตรวจว่า **Randomize Bundle IDs** (Settings → Experimental) **ปิดอยู่**
   - ห้ามเปิด เพราะจะทำให้ Bundle ID ไม่ใช่ `com.lunyx.modinstaller23086` และกลายเป็น App Clone
   - ห้ามใช้ฟีเจอร์ App Clone ใน ESign เช่นกัน
4. ก่อนติดตั้ง ROV MOD INSTALLER ให้ลบแอป ROV MOD INSTALLER รุ่นเก่าที่เซ็นด้วยใบรับรอง NongHyup ออกจาก iPhone ก่อน
   (ไม่ต้องลบ ESign)

## ขั้นที่ 7: แก้ปัญหาเบื้องต้น (อ้างอิงคู่มือทางการ)

- AltServer ต้องทำงานอยู่ และคอมพิวเตอร์กับ iPhone ต้องอยู่ Wi-Fi เดียวกัน หรือเสียบสาย USB
- ถ้าขึ้น **Could not find AltServer**: เปิด AltServer เป็น Administrator, เปิด firewall ให้ AltServer, หลีกเลี่ยง Wi-Fi สาธารณะ/โรงเรียน/ที่ทำงาน (ลองใช้ hotspot ของ iPhone) หรือเสียบสาย USB
- ตรวจว่า iTunes เปิดอยู่และเข้าสู่ระบบ Apple ID แล้ว
- ตรวจว่า iPhone กด Trust คอมพิวเตอร์แล้ว
- ถ้าติดตั้งไม่สำเร็จ ให้ลองปิด/เปิด AltServer ใหม่ หรือใช้ Apple ID อื่น
- รหัสข้อผิดพลาดที่พบบ่อย:
  - `3002` อีเมลหรือรหัสผ่าน Apple ID ไม่ถูกต้อง
  - `3018` บัญชีต้องยืนยันตัวตนแบบสองขั้นตอน
  - `1009` / `3013` ลงทะเบียน App ID ครบ 10 รายการใน 7 วันแล้ว ให้รอ App ID หมดอายุ
  - `2009` เปิดใช้งานแอปครบ 3 แอปแล้ว ให้ Deactivate แอปอื่นก่อน
  - `2013` / `3021` ข้อมูล anisette ไม่ถูกต้อง ให้ตรวจวันเวลาของคอมพิวเตอร์ และดูหัวข้อ iCloud ในคู่มือ troubleshooting
- หน้าคู่มือ troubleshooting ทางการยังมีข้อความเก่าเรื่อง iTunes/iCloud จาก Microsoft Store
  ส่วนหน้าคู่มือติดตั้ง Windows ปัจจุบันระบุให้ใช้ iTunes จาก Microsoft Store และไม่ต้องใช้ iCloud
  ถ้าเข้าสู่ระบบไม่ผ่าน ให้ทำตามหัวข้อ "What if I need to use the Windows Store version of iCloud?" ในหน้าคู่มือทางการ

## ขั้นต่อไป

นำเข้า `ModInstaller.ipa` ผ่าน AltStore ตามคู่มือ `ALTSTORE-IMPORT-IPA-TH.md`
