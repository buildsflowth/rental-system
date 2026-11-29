# ระบบจัดการห้องพัก (GitHub Pages + Supabase)

เว็บแอปจัดการห้องพัก รายวัน รายเดือน รีสอร์ท โรงแรม อพาร์ทเมนท์ สไตล์มินิมอล ใช้ได้ทั้งมือถือ แท็บเล็ต และคอมพิวเตอร์
หน้าเว็บอยู่บน GitHub Pages ฐานข้อมูลและรูปภาพอยู่บน Supabase

## ไฟล์

| ไฟล์ | หน้าที่ |
|---|---|
| `index.html` | หน้าเว็บทั้งหมด |
| `config.js` | ที่อยู่โปรเจกต์ Supabase และ Publishable key |
| `manifest.webmanifest`, `sw.js`, `pwa.js`, `icons/` | ติดตั้งเป็นแอป (PWA) บนมือถือและคอมพิวเตอร์ |
| `supabase-schema.sql` | โครงสร้างฐานข้อมูล (ใช้ตอนสร้างโปรเจกต์ Supabase ใหม่) |
| `supabase-accounts.sql` | บัญชีลูกค้า: โปรไฟล์ วันหมดอายุ สิทธิ์แอดมิน (รันต่อจากไฟล์ด้านบน) |
| `supabase/functions/admin-users/` | Edge Function สำหรับแอดมินสร้าง/ต่ออายุ/ระงับ/ลบบัญชีลูกค้า |
| `supabase/functions/cleanup-meter-photos/` | Edge Function ลบรูปมิเตอร์ที่เก่ากว่า 12 เดือน (เรียกทุกวันด้วย pg_cron) |

ลูกค้าแต่ละบัญชีใช้ได้สูงสุด 20 ห้อง (trigger `rooms_limit` ใน `supabase-accounts.sql`)

## ความปลอดภัย

- เข้าใช้ด้วยอีเมล + รหัสผ่าน (Supabase Auth)
- ทุกตารางเปิด Row Level Security: แต่ละบัญชีเห็นและแก้ได้เฉพาะข้อมูลของตัวเอง
- รูป QR / ลายเซ็น / รูปมิเตอร์ อยู่ใน Storage แบบส่วนตัว
- Publishable key ใน `config.js` เปิดเผยได้ตามปกติของ Supabase **ห้ามใส่ service_role / secret key ลงในไฟล์ใด ๆ ของ repo นี้**
