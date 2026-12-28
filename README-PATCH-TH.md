# ROV MOD Installer – Source notes

ไฟล์นี้ปรับจาก Source ที่แนบมา (`ModInstaller-Source-Fixed.zip`) โดยคงฟังก์ชันเดิมทั้งหมด
และแก้ระบบเลือก GAME FOLDER ให้ทำงานจริงบน iPhone

- รุ่นล่าสุด: **1.0.1 (build 2)**
- Bundle ID ต้นฉบับ: **`com.lunyx.modinstaller23086`**
- วิธีติดตั้งหลัก: **AltStore Classic + AltServer บน Windows** (ดู `docs/ALTSTORE-WINDOWS-TH.md`)
- ทางเลือกเดิม: ESign (ต้องใช้ Apple ID ของผู้ใช้เอง ห้ามใช้ใบรับรอง NongHyup)
- รายงานผลทดสอบและข้อจำกัด: `docs/TEST-REPORT-TH.md`

## สาเหตุของปัญหา "กด OPEN ใน Files แล้วไม่มีอะไรเกิดขึ้น"

1. **App ID ที่เซ็นแอปไม่ตรงกับ Bundle ID ของแอป**
   ระบบ Files ของ iOS จะส่งโฟลเดอร์กลับมาทาง `documentPicker(_:didPickDocumentsAt:)`
   ก็ต่อเมื่อ `application-identifier` ที่เซ็นแอป (จาก Provisioning Profile) ตรงกับ
   Bundle ID ของแอป หรือเป็นแบบ wildcard (`TEAMID.*`)
   ถ้าเซ็นด้วยใบรับรอง/โปรไฟล์ของ App ID อื่น (เช่น `com.nonghyup.nheconomy.mdm`)
   หน้าต่าง Files ยังเปิดได้ แต่ปุ่ม OPEN จะไม่ส่ง URL กลับมาเลย
   → ติดตั้งใหม่ผ่าน AltStore ด้วย Apple ID ของผู้ใช้เอง หรือใน ESign ใช้ Sign with Apple ID เท่านั้น
   แอปตรวจค่านี้ได้และแสดงคำเตือนในการ์ด "การเซ็นแอป"
2. **SwiftUI `.fileImporter` ใช้ไม่ได้กับแอปที่เซ็นเอง (self-signed)**
   Source ที่แนบมาใช้ `.fileImporter` ซึ่งในแอปที่ติดตั้งแบบ self-signed มักกดเลือกแล้วไม่มีผล
   → เปลี่ยนกลับมาใช้ `UIDocumentPickerViewController(forOpeningContentTypes: [UTType.folder], asCopy: false)`
   พร้อม Delegate ที่เก็บ reference ไว้ ไม่ตั้ง `directoryURL` และไม่หน่วงเวลาใน callback
3. **AltStore เติม Team ID ต่อท้าย Bundle ID ที่ติดตั้ง**
   AltStore Classic ลงทะเบียนแอปเป็น `com.lunyx.modinstaller23086.<TEAMID>` และฝัง Provisioning Profile
   ที่มี App ID ตรงกัน (เป็นพฤติกรรมของ AltStore เอง ไม่ใช่ App Clone)
   แอปตรวจและแยกกรณีนี้จาก App Clone / Randomize Bundle IDs และแสดงค่าจริงในการ์ดการเซ็นแอป

## สิ่งที่แก้ในรอบล่าสุด (AltStore + การทดสอบ Folder Picker)

1. `ModInstaller/SigningInfo.swift`
   - อ่าน `application-identifier`, Team ID, ชื่อและวันหมดอายุของ Provisioning Profile
   - ตรวจ Bundle ID ต้นฉบับ / ส่วนต่อท้าย Team ID ของ AltStore / App Clone / Randomize Bundle IDs / Profile หมดอายุ
   - แสดงข้อมูลการเซ็นแอปทุกครั้ง (ไม่แสดงเฉพาะตอนมีปัญหา) เพื่อใช้ตรวจหลังติดตั้ง
2. `ModInstaller/ModInstallerModel.swift`
   - เพิ่มผลทดสอบ Folder Picker แยกอิสระจากผลตรวจโครงสร้างเกม:
     `folderPickerReceived`, `folderPickerName`, `folderPickerPath`, `folderScopeStatus`,
     `folderReadStatus`, `folderWriteStatus`
   - `inspectPickedFolder` ทดสอบอ่าน/เขียนจริงใน security scope เดียว และทดสอบเขียนบนโฟลเดอร์ที่เลือกแม้ไม่ใช่โฟลเดอร์เกม (เช่น TEST)
   - ถ้าเลือกโฟลเดอร์ TEST จะยังแสดงชื่อโฟลเดอร์และผล READ/WRITE แต่สถานะเกมเป็น `GAME NOT FOUND` และปุ่ม INSTALL MOD ถูกปิด
   - ไม่แสดง `INSTALL SUCCESS` ถ้าเขียนไฟล์จริงไม่ผ่าน (ตรวจไฟล์หลังเขียนและ rollback ตามเดิม)
3. `ModInstaller/ContentView.swift`
   - การ์ด `APP SIGNING OK` / `การเซ็นแอป` แสดง Bundle ID, App ID, Profile App ID, Team ID, วันหมดอายุ, เวอร์ชัน
   - การ์ด `FOLDER PICKER TEST`: FOLDER PICKER CALLBACK, SELECTED FOLDER, SELECTED FOLDER PATH,
     SECURITY-SCOPED ACCESS, READ TEST, WRITE TEST
4. `ModInstaller/FolderPicker.swift`
   - ข้อความแจ้งเมื่อหน้าต่าง Files ปิดโดยไม่มี callback ครอบคลุม AltStore และ ESign
5. `ModInstaller.xcodeproj/project.pbxproj`, `project.yml`
   - เพิ่มเวอร์ชันเป็น 1.0.1 (build 2); Bundle ID คงเดิม `com.lunyx.modinstaller23086`
6. `.github/workflows/build-ipa.yml`
   - ข้อความ release อัปเดตสำหรับ AltStore (ยัง build และ fake-sign IPA เหมือนเดิม)
7. `docs/ALTSTORE-WINDOWS-TH.md`, `docs/ALTSTORE-IMPORT-IPA-TH.md`, `docs/TEST-REPORT-TH.md`
   - คู่มือ Windows/AltStore, คู่มือ import IPA และรายงานผลทดสอบ/ข้อจำกัด

## ฟังก์ชันเดิมที่ยังคงอยู่

- Native iOS Folder Picker (`UIDocumentPickerViewController`, `UTType.folder`, `asCopy: false`)
- SELECT GAME FOLDER / SCAN GAME FOLDER / GAME FOLDER CONNECTED / GAME FOLDER LOCATION
- Security-Scoped Bookmark (บันทึกไว้หลังเลือกโฟลเดอร์ ตรวจสิทธิ์ใหม่เมื่อเปิดแอป)
- IMPORT MOD ZIP (แตก ZIP เก็บโครงสร้างเดิม), Recursive Folder Scanning
- จับคู่ไฟล์ MOD ตาม relative path, แทนที่/เพิ่มไฟล์, สำรองก่อนเขียน, ตรวจผลหลังเขียน, rollback
- INSTALL MOD / INSTALL PROGRESS / RESTORE BACKUP
- USE APP FOLDER (สำรอง) สำหรับโฟลเดอร์ใน Documents ของแอป

## วิธี Build เป็น IPA

- อัตโนมัติ: push ขึ้น `main` แล้ว GitHub Actions (`Build IPA`) จะรัน
  `xcodebuild -project ModInstaller.xcodeproj -scheme ModInstaller` บน macOS runner
  แล้วอัปโหลด `ModInstaller.ipa` ไว้ที่ release `latest`
  - หมายเหตุ: เครื่อง Windows ไม่สามารถรัน Xcode ได้โดยตรง ต้อง build ผ่าน GitHub Actions (macOS) เท่านั้น
- บน Mac: เปิด `ModInstaller.xcodeproj` ใน Xcode → Product > Archive → Distribute App → Export IPA
- IPA ที่ได้เป็น ad-hoc signed ไม่มี Provisioning Profile ฝังอยู่ AltStore/AltServer จะเซ็นใหม่ด้วย Apple ID ของผู้ใช้

## วิธีติดตั้งผ่าน AltStore (สรุป)

1. ทำตาม `docs/ALTSTORE-WINDOWS-TH.md` เพื่อติดตั้ง AltServer + AltStore
2. ทำตาม `docs/ALTSTORE-IMPORT-IPA-TH.md` เพื่อนำเข้า `ModInstaller.ipa`
3. ตรวจการ์ด `APP SIGNING OK` ในแอป แล้วทดสอบ Folder Picker ตาม `docs/TEST-REPORT-TH.md`

## ทางเลือก: ESign

1. เปิด `ModInstaller.ipa` ใน ESign → Signature
2. เลือก **Sign with Apple ID** แล้วล็อกอินด้วย Apple ID ของคุณเอง
3. **ห้ามเลือกใบรับรอง NongHyup** (`com.nonghyup.nheconomy.mdm`) และห้ามเปิด App Clone
4. เซ็นและติดตั้ง → เปิดแอป → การ์ดการเซ็นแอปต้องเป็นสีเขียว

## สิ่งที่ยังไม่ได้ทดสอบบน iPhone จริง

- รอบนี้ยังไม่ได้ build/test บน iPhone จริง (ไม่มี macOS/Xcode และไม่มีอุปกรณ์ในสภาพแวดล้อมนี้)
- ตรวจสอบได้เฉพาะการ compile ผ่าน GitHub Actions และตรวจโครงสร้าง IPA ในเครื่อง Windows
- ต้องทดสอบบนเครื่องจริง: การเลือกโฟลเดอร์ TEST, การเลือกโฟลเดอร์ RoV, bookmark หลังปิด/เปิดแอป,
  การเขียนไฟล์ลงโฟลเดอร์ RoV, การติดตั้ง MOD และ RESTORE BACKUP
