# นำเข้า ModInstaller.ipa ผ่าน AltStore และตรวจสอบการเซ็นแอป

คู่มือนี้ใช้หลังจากติดตั้ง AltServer และ AltStore ตาม `ALTSTORE-WINDOWS-TH.md` แล้ว

> **ความปลอดภัย:** กรอกรหัสผ่าน Apple ID หรือรหัสยืนยัน 2FA เฉพาะในหน้าต่างของ AltStore/AltServer เท่านั้น
> ห้ามส่งให้ AI หรือบุคคลอื่น

## 1. เตรียมไฟล์ ModInstaller.ipa ให้อยู่บน iPhone

เลือกวิธีใดวิธีหนึ่ง:

**วิธี A: ดาวน์โหลดบน iPhone โดยตรง (ง่ายที่สุด)**

1. เปิด Safari บน iPhone
2. ไปที่ลิงก์ไฟล์ล่าสุด:
   https://github.com/thefirstm446-blip/ModInstaller/releases/latest/download/ModInstaller.ipa
3. เมื่อถามว่าต้องการดาวน์โหลดหรือไม่ ให้กด **Download**
4. ไฟล์จะอยู่ใน **Files → Downloads** (หรือ **On My iPhone → Downloads** ตามการตั้งค่า Safari)

**วิธี B: ส่งไฟล์จาก Windows ไปที่ iPhone**

1. ส่ง `ModInstaller.ipa` ผ่าน iCloud Drive, Google Drive หรือแอปแชทที่บันทึกไฟล์ลง Files ได้
2. บน iPhone ให้เปิดไฟล์และเลือก **Save to Files** ไว้ใน **On My iPhone** หรือ **iCloud Drive**

## 2. เตรียม AltServer ก่อนติดตั้ง

1. เปิด **AltServer** บน Windows (คลิกขวา → Run as administrator)
2. ตรวจว่า iTunes เปิดอยู่ และเข้าสู่ระบบ Apple ID แล้ว
3. ตรวจว่า iPhone ต่อ Wi-Fi เดียวกับคอมพิวเตอร์ หรือเสียบสาย USB และปลดล็อกหน้าจอ
4. ตรวจว่า AltStore ยังเปิดได้ (ถ้าหมดอายุ ให้ติดตั้ง AltStore ซ้ำผ่าน AltServer โดยไม่ต้องลบ AltStore เดิม)

## 3. นำเข้า IPA ผ่าน AltStore

1. เปิดแอป **AltStore** บน iPhone
2. ไปที่แท็บ **My Apps**
3. แตะปุ่ม **+** ที่มุมซ้ายบน
4. เลือกไฟล์ **ModInstaller.ipa** จาก Files
5. รอ AltStore ส่งไฟล์ไปให้ AltServer เพื่อเซ็นด้วย Apple ID ของผู้ใช้และติดตั้งลงเครื่อง
   - ห้ามล็อกหน้าจอหรือปิด AltStore ระหว่างติดตั้ง
   - ถ้ามีหน้ารอหรือถามรหัสผ่าน/2FA ให้กรอกในหน้าต่างทางการของ AltStore
6. เมื่อเสร็จ แอป **MOD Installer** จะปรากฏใน **My Apps** และบนหน้าจอ Home
7. ถ้าเปิดแอปแล้วมีข้อความว่าไม่สามารถตรวจสอบนักพัฒนาได้ ให้ไปที่
   **Settings → General → VPN & Device Management** → แตะชื่อ Apple ID → **Trust**

## 4. ตรวจสอบ Bundle ID และ Provisioning Profile ในแอป

เปิดแอป **ROV MOD INSTALLER** แล้วดูการ์ดด้านบนสุด (**APP SIGNING OK** หรือ **การเซ็นแอป**)

ค่าที่ควรเห็นเมื่อติดตั้งผ่าน AltStore สำเร็จ:

- **Bundle ID:** `com.lunyx.modinstaller23086.<TEAMID>` (AltStore เติม Team ID ต่อท้ายให้อัตโนมัติ)
- **Original Bundle ID:** `com.lunyx.modinstaller23086` (ค่าต้นฉบับในโปรเจกต์และใน IPA)
- **Signed App ID:** `<TEAMID>.com.lunyx.modinstaller23086.<TEAMID>`
- **Profile App ID:** ค่าเดียวกับ Signed App ID
- **Team ID:** Team ID ของ Apple ID ผู้ใช้
- **Profile:** VALID และมีวันหมดอายุประมาณ 7 วันหลังติดตั้ง
- **App version:** 1.0.1 (2)

ถ้าการ์ดเป็นสีส้ม ให้อ่านข้อความแจ้งเตือน:

- App ID ไม่ตรงกับ Bundle ID → ห้ามใช้ใบรับรอง NongHyup ให้ติดตั้งใหม่ผ่าน AltStore
- Bundle ID ถูกเปลี่ยนเป็นค่าแบบสุ่ม/ต่อท้ายไม่ใช่ Team ID → ปิด **Randomize Bundle IDs** ใน AltStore Settings → Experimental แล้วติดตั้งใหม่ (อย่าใช้ App Clone)
- Profile หมดอายุ → เปิด AltStore → My Apps → Refresh All

> หมายเหตุ: การเติม Team ID ต่อท้าย Bundle ID เป็นพฤติกรรมการเซ็นแอปของ AltStore Classic เอง
> ไม่ใช่ App Clone และไม่ทำให้ Folder Picker พัง เพราะ App ID ใน Provisioning Profile ตรงกับ Bundle ID ที่ติดตั้ง
> ส่วน Bundle ID ในไฟล์ IPA และโปรเจกต์ยังเป็น `com.lunyx.modinstaller23086` ตามเดิม

## 5. รักษาแอปไม่ให้หมดอายุ

- เปิด AltStore → **My Apps** → **Refresh All** อย่างน้อยสัปดาห์ละครั้งก่อนครบ 7 วัน
- ต้องเปิด AltServer บน Windows และเชื่อมต่อ iPhone ได้ (Wi-Fi เดียวกันหรือสาย USB)
- ถ้า AltStore หมดอายุเอง ให้ติดตั้ง AltStore ซ้ำผ่าน AltServer (ไม่ต้องลบ AltStore ก่อน)
- ถ้าแอปหมดอายุและเปิดไม่ได้ ให้ Refresh ใน AltStore หรือลบแล้วติดตั้ง IPA ใหม่อีกครั้ง
  (ข้อมูลในแอป เช่น bookmark และ backup อาจหายเมื่อลบแอป)

## 6. ขั้นต่อไป: ทดสอบ Folder Picker

หลังตรวจการ์ดการเซ็นแอปแล้ว ให้ทำตามหัวข้อ "ทดสอบ Folder Picker" ใน `TEST-REPORT-TH.md`
เริ่มจากโฟลเดอร์ TEST ก่อน แล้วจึงเลือกโฟลเดอร์ RoV จริง
