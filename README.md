# Cloud Computing: Phone Rental

Proyek individu Cloud Computing (AWS), Week 12 (Design & AWS Setup) dan Week 14
(Deployment, Testing, dan Evaluasi). Sistem rental HP berbasis serverless (Track C).

- **Nama:** Aqidatul Izzah
- **NIM:** 24/533730/TK/59137
- **Track:** C (Serverless)
- **Runtime:** Python 3.15 (AWS Lambda)
- **Region:** us-east-1 (AWS Learner Lab)
- **Video demo:** [Video demo sistem rental HP_533730](https://drive.google.com/file/d/1xQG5Ap_TcqCWtdM3lV4NYTCmu7Qq2YoT/view?usp=sharing)

## Ringkasan

Pengguna dapat mencatat penyewaan HP, melihat statusnya, memperbarui status saat
HP dikembalikan (termasuk denda jika terlambat), dan menghapus catatan. Setiap
operasi CRUD dibuat sebagai satu fungsi Lambda terpisah (microservices, bukan
monolitik).

## Arsitektur

Ada dua versi karena pembatasan izin di AWS Learner Lab sandbox.

### 1. Arsitektur target (desain)

Client -> API Gateway -> Lambda (satu fungsi per operasi) -> DynamoDB (tabel `Rentals`),
log ke CloudWatch. Diagram: [`docs/architecture-target.png`](docs/architecture-target.png)

### 2. Arsitektur as-built (varian sandbox, yang dijalankan)

Client (Postman) -> Lambda Function URL -> Lambda (satu fungsi per operasi) -> S3
(bucket `phone-rental-533730`), log ke CloudWatch. Semua Lambda memakai role `LabRole`.
Diagram: [`docs/architecture-sandbox.png`](docs/architecture-sandbox.png)

Alur request:

1. Client mengirim request HTTPS ke Function URL milik fungsi yang dituju.
2. Lambda (role `LabRole`) memvalidasi input.
3. Lambda membaca, menulis, atau menghapus objek JSON di bucket S3 privat.
4. Log setiap eksekusi masuk ke CloudWatch Logs.

### Alasan varian sandbox

| Aksi                                          | Hasil   | Bukti                                        |
| --------------------------------------------- | ------- | -------------------------------------------- |
| `dynamodb:CreateTable`                        | Ditolak | `evidence/01-error-dynamodb-createtable.png` |
| `apigateway:POST` pada `/restapis` (REST API) | Ditolak | `evidence/02-error-apigw-rest-api.png`       |
| `apigateway:PUT` pada `/apis` (HTTP API)      | Ditolak | `evidence/03-error-apigw-http-api.png`       |

Karena itu DynamoDB diganti S3 dan API Gateway diganti Lambda Function URL pada
implementasi.

### Layanan AWS yang digunakan

| Layanan                | Fungsi dalam sistem                                                                                                              |
| ---------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| AWS Lambda             | Empat fungsi CRUD (`rental-createRental`, `rental-getRental`, `rental-updateRental`, `rental-deleteRental`), runtime Python 3.15 |
| Lambda Function URL    | Endpoint HTTPS per fungsi (auth `NONE`, hanya untuk pengujian)                                                                   |
| Amazon S3              | Penyimpanan data sewa, bucket privat `phone-rental-533730`                                                                       |
| AWS IAM                | Role `LabRole` bawaan Learner Lab sebagai execution role semua Lambda                                                            |
| Amazon CloudWatch Logs | Log eksekusi tiap Lambda                                                                                                         |

### Trade-off pemilihan layanan

| Pilihan                                     | Kelebihan                                                              | Kekurangan                                                                                                                              |
| ------------------------------------------- | ---------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| S3 sebagai penyimpanan (pengganti DynamoDB) | Tersedia di sandbox, sederhana, murah, durabilitas tinggi              | Tidak ada query atau indeks, tidak ada transaksi, tulis bersamaan pada objek yang sama bisa saling menimpa                              |
| Function URL (pengganti API Gateway)        | Tersedia di sandbox, tanpa konfigurasi routing                         | Tidak ada routing method per route, tidak ada throttling atau API key bawaan, auth `NONE` berarti terbuka untuk siapa pun yang tahu URL |
| Satu Lambda per operasi                     | Izin dan log terpisah, deploy per fungsi, sesuai prinsip microservices | Ada kode pembantu yang diulang di tiap fungsi, jumlah fungsi lebih banyak                                                               |
| `LabRole` untuk semua fungsi                | Satu-satunya role yang bisa dipakai di Learner Lab                     | Izin lebih luas dari prinsip least privilege                                                                                            |

## Entitas `Rental`

| Atribut       | Tipe              | Keterangan                              |
| ------------- | ----------------- | --------------------------------------- |
| rentalId      | String            | UUID, dibuat otomatis oleh Lambda       |
| phoneModel    | String            | Model HP, misalnya "Samsung Galaxy A15" |
| renterName    | String            | Nama penyewa                            |
| renterContact | String            | Kontak penyewa (nomor HP/email)         |
| rentDate      | String (ISO 8601) | Tanggal mulai sewa                      |
| dueDate       | String (ISO 8601) | Batas pengembalian                      |
| dailyRate     | Number            | Tarif sewa per hari (Rp)                |
| status        | String            | `RENTED` atau `RETURNED`                |
| returnDate    | String atau null  | Tanggal kembali, diisi saat `RETURNED`  |
| lateFee       | Number            | Denda keterlambatan (Rp), default 0     |

Penyimpanan: satu objek JSON per sewa dengan key `rentals/{rentalId}.json`.

**Aturan denda:** `lateDays = max(0, returnDate - dueDate)` (hari),
`lateFee = lateDays x dailyRate x 2`. Dihitung dan disimpan oleh `updateRental` saat
status diubah ke `RETURNED`.

Contoh: `dueDate` 2026-11-29, `returnDate` 2026-12-01, `dailyRate` 300000
-> 2 hari x Rp 300.000 x 2 = **Rp 1.200.000**.

## Endpoint API

Setiap fungsi punya Function URL sendiri (URL tidak dicantumkan di repo). Pada varian
sandbox, id dikirim lewat query string (`?id=<rentalId>`). Method HTTP tidak dicek oleh
kode; pemisahan method per route baru terjadi pada arsitektur target (API Gateway).

| Operasi | Method | Endpoint as-built                       | Route target           | Fungsi Lambda         | Sukses | Gagal    |
| ------- | ------ | --------------------------------------- | ---------------------- | --------------------- | ------ | -------- |
| Create  | POST   | `<createUrl>` (body JSON)               | `POST /rentals`        | `rental-createRental` | 201    | 400      |
| Read    | GET    | `<getUrl>?id=<rentalId>`                | `GET /rentals/{id}`    | `rental-getRental`    | 200    | 400, 404 |
| Update  | PUT    | `<updateUrl>?id=<rentalId>` (body JSON) | `PUT /rentals/{id}`    | `rental-updateRental` | 200    | 400, 404 |
| Delete  | DELETE | `<deleteUrl>?id=<rentalId>`             | `DELETE /rentals/{id}` | `rental-deleteRental` | 200    | 400, 404 |

Catatan respons:

- Error yang tidak ditangani kode (misalnya bucket tidak ditemukan) dikembalikan oleh
  Function URL sebagai **502** dengan pesan `Internal Server Error`.
- Body create wajib: `phoneModel`, `renterName`, `renterContact`, `rentDate`,
  `dueDate` (format `YYYY-MM-DD`), dan `dailyRate` (angka positif).
- Body update boleh sebagian. Nilai `status` hanya `RENTED` atau `RETURNED`.

## Struktur repo

```
.
├── deploy/            skrip AWS CLI: deploy.sh dan cleanup.sh
├── docs/              diagram arsitektur dan design brief
├── evidence/          screenshot dan bukti pengujian AWS (01-58)
├── src/               kode Lambda (satu folder per fungsi)
│   ├── createRental/  lambda_function.py + test-event.json
│   ├── getRental/
│   ├── updateRental/
│   └── deleteRental/
├── requirements.txt   dependensi (boto3)
└── README.md
```

Dependensi: `boto3` (sudah tersedia di runtime Lambda; `requirements.txt` untuk
dokumentasi dan pengujian lokal).

Catatan: riwayat commit awal memuat fungsi `createLoan` dari konsep awal (peminjaman).
Konsep itu diganti menjadi `Rental` (rental HP) dan fungsinya diganti `createRental`.

## Langkah deployment

Deployment aktual dilakukan lewat AWS Console. Skrip `deploy/deploy.sh` adalah
padanannya dalam AWS CLI dan tidak dipakai untuk deployment ini.

### Lewat Console (yang dijalankan)

1. Mulai **Learner Lab** (Start Lab), buka AWS Console, pastikan region **us-east-1**.
2. **S3:** buat bucket `phone-rental-533730` dengan **Block all public access** aktif.
3. **Lambda:** buat empat fungsi dengan runtime **Python 3.15**, execution role
   **LabRole** (existing role):
   `rental-createRental`, `rental-getRental`, `rental-updateRental`, `rental-deleteRental`.
   Tempel `lambda_function.py` dari `src/<fungsi>/` lalu klik **Deploy**.
4. **Environment variable** di tiap fungsi: `BUCKET_NAME` = `phone-rental-533730`.
5. Uji tiap fungsi dengan `test-event.json` di tab **Test**.
6. **Function URL:** pada tiap fungsi, buat Function URL dengan auth **NONE**
   (hanya untuk pengujian).
7. Uji CRUD lewat Postman dengan variabel `createUrl`, `getUrl`, `updateUrl`,
   `deleteUrl`, dan `rentalId`.

### Lewat AWS CLI (alternatif)

```
export RUNTIME=python3.15
bash deploy/deploy.sh
```

Skrip membuat bucket, empat fungsi, dan Function URL. Kredensial AWS diatur lewat
`aws configure` atau environment variable di komputer sendiri, tidak disimpan di repo.

## Langkah cleanup

Lakukan setelah semua bukti dan video selesai. Urutannya:

1. Hapus **Function URL** di keempat fungsi (**Configuration -> Function URL -> Delete**).
2. Kosongkan lalu hapus bucket S3 `phone-rental-533730` (**Empty**, lalu **Delete**).
3. Hapus keempat fungsi Lambda.
4. Hapus log group `/aws/lambda/rental-*` di CloudWatch Logs (jika diizinkan).
5. Hapus nilai URL dari variabel Postman.
6. Klik **End Lab** di AWS Academy.

Alternatif CLI: `bash deploy/cleanup.sh`.

## Pengujian dan bukti

Semua screenshot ada di folder `evidence/` (akun, Lab ID, email, dan Function URL
sudah ditutup). Bukti 01-42 dari Week 12, bukti 43-58 dari Week 14.

### Bukti fungsional dan deployment

| No    | Bukti                                                                                       | File                                                                                  |
| ----- | ------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------- |
| 01-03 | Error izin: DynamoDB `CreateTable`, REST API, HTTP API                                      | `01-error-dynamodb-createtable`, `02-error-apigw-rest-api`, `03-error-apigw-http-api` |
| 04-06 | Bucket S3 `phone-rental-533730` (form, terbuat, Block Public Access)                        | `04-s3-create-bucket-form`, `05-s3-bucket-created`, `06-s3-block-public-access`       |
| 07-13 | `rental-createRental`: form, kode, env var, LabRole, tes 201 dan 400, objek di S3           | `07-lambda-create-form` sampai `13-s3-object-created`                                 |
| 14-17 | `rental-getRental`: kode, env var, tes 200 dan 404                                          | `14-lambda-getRental-code` sampai `17-lambda-getRental-test-404`                      |
| 18-22 | `rental-updateRental`: kode, env var, tes 200 (lateFee 1200000) dan 400, get setelah update | `18-lambda-updateRental-code` sampai `22-lambda-getRental-after-update`               |
| 23-27 | `rental-deleteRental`: kode, env var, tes 200 dan 404, S3 setelah hapus                     | `23-lambda-deleteRental-code` sampai `27-s3-after-delete`                             |
| 28-31 | Konfigurasi Function URL empat fungsi (auth NONE, URL ditutup sebagian)                     | `28-function-url-createRental` sampai `31-function-url-deleteRental`                  |
| 32-34 | Postman Create: 201, objek di S3, 400                                                       | `32-postman-create-201` sampai `34-postman-create-400`                                |
| 35-36 | Postman Get: 200 dan 404                                                                    | `35-postman-get-200`, `36-postman-get-404`                                            |
| 37-39 | Postman Update: 200, 400, get setelah update                                                | `37-postman-put-200` sampai `39-postman-get-after-update`                             |
| 40-41 | Postman Delete: 200 dan 404                                                                 | `40-postman-delete-200`, `41-postman-delete-404`                                      |
| 42    | Function URL sudah dihapus setelah pengujian Week 12                                        | `42-function-url-deleted`                                                             |

### Uji persistensi data (Week 14)

Tujuan: data tetap ada walaupun Lambda dimulai ulang.

1. Create rental baru (201), objek `rentals/<rentalId>.json` muncul di S3.
2. Environment variable tambahan `RESTART_TEST=1` ditambahkan di `rental-getRental`
   untuk memaksa lingkungan eksekusi baru, lalu dihapus kembali.
3. Get rental yang sama mengembalikan **200** dengan data identik.

| No  | Bukti                   | File                           |
| --- | ----------------------- | ------------------------------ |
| 43  | Create 201              | `43-persist-create-201`        |
| 44  | Objek di S3             | `44-persist-s3-object`         |
| 45  | Get 200 setelah restart | `45-persist-get-after-restart` |

### Uji keamanan (Week 14)

| No  | Pengujian                                   | Hasil                                      | File                                  |
| --- | ------------------------------------------- | ------------------------------------------ | ------------------------------------- |
| 46  | Block Public Access bucket aktif            | On, semua opsi aktif                       | `46-security-block-public-access`     |
| 47  | Akses langsung ke Object URL S3 tanpa login | `AccessDenied` (403)                       | `47-security-s3-direct-access-denied` |
| 48  | Create dengan `dailyRate` negatif           | 400, `dailyRate must be a positive number` | `48-security-invalid-rate`            |
| 49  | Create dengan JSON rusak                    | 400, `Invalid JSON`                        | `49-security-invalid-json`            |
| 50  | Get dengan id bukan UUID                    | 400, `Invalid or missing rental id`        | `50-security-invalid-id`              |
| 51  | Update dengan `dueDate` sebelum `rentDate`  | 400, `dueDate must not be before rentDate` | `51-security-invalid-date`            |
| 52  | Execution role Lambda                       | `LabRole`                                  | `52-security-lambda-labrole`          |
| 53  | Halaman IAM `LabRole`                       | Ringkasan role dan permissions             | `53-security-iam-labrole`             |

### Uji kegagalan dan pemulihan (Week 14)

Skenario: Lambda `rental-getRental` kehilangan akses ke penyimpanan karena konfigurasi
salah.

1. `BUCKET_NAME` diubah menjadi `phone-rental-533730-missing`.
2. Get rental mengembalikan **502** (`Internal Server Error`). Log CloudWatch
   menampilkan error `NoSuchBucket`.
3. `BUCKET_NAME` dikembalikan ke `phone-rental-533730`.
4. Get rental yang sama kembali **200** dengan data utuh. Data tidak hilang karena yang
   rusak hanya konfigurasi Lambda, bukan isi bucket.

| No  | Tahap                         | File                              |
| --- | ----------------------------- | --------------------------------- |
| 54  | Env var salah                 | `54-failure-wrong-bucket-env`     |
| 55  | Respons 502                   | `55-failure-get-502`              |
| 56  | Log CloudWatch `NoSuchBucket` | `56-failure-cloudwatch-log`       |
| 57  | Env var dipulihkan            | `57-recovery-bucket-env-restored` |
| 58  | Get 200 setelah pemulihan     | `58-recovery-get-200`             |

## Keamanan

- Semua Lambda memakai `LabRole` bawaan Learner Lab (pembuatan role baru dibatasi).
- Bucket S3 privat (Block Public Access aktif), akses langsung ditolak (bukti 46-47).
- Input divalidasi di Lambda dan ditolak dengan 400 sebelum menyentuh S3 (bukti 48-51).
- Function URL dengan auth `NONE` bisa dipanggil siapa pun yang tahu URL-nya. Karena
  itu dipakai hanya untuk pengujian, URL tidak dipublikasikan di repo, dan dihapus
  setelah bukti dan video selesai. Untuk produksi, pakai API Gateway dengan otorisasi
  atau Function URL dengan auth `AWS_IAM`.
- Kredensial AWS tidak disimpan di repo (lihat `.gitignore`).

## Status

- [x] Struktur repo
- [x] Diagram arsitektur target dan as-built
- [x] Bucket S3
- [x] Empat Lambda CRUD (tes 200/201, 400, 404, denda keterlambatan)
- [x] Uji CRUD lewat Function URL dan Postman
- [x] Uji persistensi
- [x] Uji keamanan
- [x] Uji kegagalan dan pemulihan
- [x] `requirements.txt` dan skrip deploy/cleanup
- [x] Video demo (isi tautan di bagian atas)
- [x] Cleanup resource AWS setelah video selesai

Catatan: DynamoDB dan API Gateway diblokir di sandbox, sehingga arsitektur target
tidak dapat dijalankan.
