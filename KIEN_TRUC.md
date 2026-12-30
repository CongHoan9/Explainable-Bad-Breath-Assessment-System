# Mã nguồn theo kiến trúc BreathCare AI

Các mục dưới đây đi theo luồng xử lý của ứng dụng Android trong bản HYUTE. Sau khi xác nhận ảnh, việc đo rêu và trả lời bảng hỏi diễn ra song song. Hai nhánh gặp nhau tại bước đánh giá. Các slide 11–16 trình bày dữ liệu, huấn luyện, đóng gói và kiểm thử ngoại tuyến.

## Cách đọc

Mỗi đường dẫn trỏ tới một tệp trong thư mục App. Tên lớp hoặc hàm giúp tìm đúng đoạn xử lý khi số dòng thay đổi.

## 1. Thu nhận ảnh (slide 3, 5)

Camera giữ khung hình mới nhất. Ảnh thư viện bỏ qua bước chờ ổn định. Hai luồng cùng chuyển ảnh tĩnh đến bước nhận diện.

- [Điều khiển camera](lib/ui/man_hinh_chup_anh.dart#L365) trong `man_hinh_chup_anh.dart`, dòng 365
- [Điều phối YOLO và U-Net](lib/engine/vision/thu_nhan_anh/quet_khung_hinh.dart#L16) trong `quet_khung_hinh.dart`, dòng 16
- [Lấy mẫu và xoay ảnh](lib/engine/vision/thu_nhan_anh/khung_hinh_camera.dart#L31) trong `khung_hinh_camera.dart`, dòng 31
- [Xác nhận ổn định](lib/engine/vision/thu_nhan_anh/dieu_kien_tu_chup.dart#L30) trong `dieu_kien_tu_chup.dart`, dòng 30
- [Kiểm tra vùng giữa khung](lib/engine/vision/thu_nhan_anh/kiem_tra_khung_hinh.dart#L8) trong `kiem_tra_khung_hinh.dart`, dòng 8
- [Đọc ảnh tĩnh](lib/engine/vision/danh_gia_anh_sau_chup_onnx.dart#L285) trong `danh_gia_anh_sau_chup_onnx.dart`, dòng 285

## 2. Phát hiện bằng YOLO11n (slide 4–5)

Ảnh RGB đi qua bước chuẩn hóa. YOLO11n trả về khung lưỡi và độ tin cậy. Bộ lọc loại các khung trùng nhau trước khi kiểm tra vị trí.

- [Phát hiện và giải mã](lib/engine/vision/phat_hien_luoi/yolo11n.dart#L6) trong `yolo11n.dart`, dòng 6
- [Loại khung trùng](lib/engine/vision/phat_hien_luoi/yolo11n.dart#L118) trong `yolo11n.dart`, dòng 118
- [Chuẩn hóa ảnh](lib/engine/vision/tien_xu_ly_anh_thi_giac.dart#L34) trong `tien_xu_ly_anh_thi_giac.dart`, dòng 34

## 3. Kiểm tra chất lượng ảnh (slide 4–5)

Khi quét camera, ứng dụng dùng phương sai Laplacian và tỉ lệ điểm ảnh tối, sáng, lóa. MobileNetV3 IQA hoạt động ở các nhánh có yêu cầu đánh giá bằng mô hình. Bước chỉ định vị bỏ qua IQA.

- [Độ nét và ánh sáng](lib/engine/vision/chat_luong_anh/chi_so_ky_thuat.dart#L8) trong `chi_so_ky_thuat.dart`, dòng 8
- [Đánh giá lại ảnh tĩnh](lib/engine/vision/danh_gia_anh_sau_chup_onnx.dart#L552) trong `danh_gia_anh_sau_chup_onnx.dart`, dòng 552
- [MobileNetV3 IQA](lib/engine/vision/chat_luong_anh/mobilenet_v3.dart#L75) trong `mobilenet_v3.dart`, dòng 75
- [IQA trên LiteRT](lib/engine/vision/chat_luong_anh/kiem_tra_litert.dart#L10) trong `kiem_tra_litert.dart`, dòng 10

## 4. Tách bề mặt lưỡi (slide 5–6)

Mobile U-Net xác nhận khung trước khi chụp. Trên ảnh tĩnh, mặt nạ toàn lưỡi giới hạn vùng phân tích. Nếu chưa có mặt nạ phù hợp, nhánh LiteRT có thể dùng MobileSAMv2.

- [Phân đoạn Mobile U-Net](lib/engine/vision/phan_doan_luoi/mobile_unet.dart#L6) trong `mobile_unet.dart`, dòng 6
- [Đối chiếu với khung YOLO](lib/engine/vision/quy_trinh_phan_tich_luoi.dart#L31) trong `quy_trinh_phan_tich_luoi.dart`, dòng 31
- [Dự phòng MobileSAMv2](lib/engine/vision/phan_doan_luoi/mobilesam_v2.dart#L10) trong `mobilesam_v2.dart`, dòng 10
- [Làm sạch mặt nạ](lib/engine/vision/hinh_hoc_luoi.dart#L45) trong `hinh_hoc_luoi.dart`, dòng 45

## 5. Trục lưỡi và lưới A–F (slide 7)

PCA tìm trục chính của mặt nạ. Bề rộng hai phía giúp xác định hướng gốc–đầu. Người dùng có thể chỉnh mốc trước khi xác nhận.

- [Ước tính trục PCA](lib/engine/vision/chia_vung_luoi/truc_luoi_pca.dart#L6) trong `truc_luoi_pca.dart`, dòng 6
- [Dựng hệ tọa độ](lib/engine/vision/chia_vung_luoi/luoi_sau_vung.dart#L6) trong `luoi_sau_vung.dart`, dòng 6
- [Hiển thị đường chia](lib/engine/vision/hien_thi_mat_na_luoi.dart#L179) trong `hien_thi_mat_na_luoi.dart`, dòng 179

## 6. Gợi ý màu và MobileSAM (slide 8–9)

CIELAB tạo điểm gợi ý từ mô đỏ tham chiếu. MobileSAM đề xuất ba mặt nạ. Ứng dụng chọn ứng viên đủ điều kiện, loại vùng lóa và phần ngoài lưỡi. Ở bước này màu được dùng để tìm vùng rêu.

- [Điểm dương và âm](lib/engine/vision/phan_doan_reu/goi_y_cielab.dart#L32) trong `goi_y_cielab.dart`, dòng 32
- [Gọi bộ giải mã](lib/engine/vision/phan_doan_reu/mobilesam.dart#L10) trong `mobilesam.dart`, dòng 10
- [Xếp hạng và chọn mặt nạ](lib/engine/vision/phan_doan_reu/goi_y_cielab.dart#L194) trong `goi_y_cielab.dart`, dòng 194
- [Suy luận Android](android/app/src/main/kotlin/com/example/mobileapp/mobileapp/LiteRtTongueRuntime.kt#L84) trong `LiteRtTongueRuntime.kt`, dòng 84
- [Nhánh ONNX dự phòng](lib/engine/vision/quy_trinh_phan_tich_luoi.dart#L247) trong `quy_trinh_phan_tich_luoi.dart`, dòng 247

## 7. Đo độ phủ rêu (slide 10)

Độ phủ bằng 100 lần số điểm ảnh rêu chia cho số điểm ảnh lưỡi trong phạm vi đo. Tổng toàn lưỡi tính theo diện tích. Một phần ba phía sau được đếm riêng, hẹp hơn hàng A–C.

- [Đếm từng vùng và phần sau](lib/engine/vision/do_phu_reu/do_phu_theo_vung.dart#L7) trong `do_phu_theo_vung.dart`, dòng 7
- [Tỉ lệ phần trăm](lib/engine/vision/kieu_du_lieu_thi_giac.dart#L171) trong `kieu_du_lieu_thi_giac.dart`, dòng 171
- [Dữ liệu sáu vùng](lib/engine/vision/kieu_du_lieu_thi_giac.dart#L216) trong `kieu_du_lieu_thi_giac.dart`, dòng 216

## 8. Bảng hỏi và chu kỳ 7 ngày (slide 3, 10)

Ứng dụng xử lý ảnh khi người dùng trả lời. Mốc 7 ngày tính từ lần đánh giá đầy đủ gần nhất của cùng người. Các lần theo dõi không đặt lại mốc này.

- [Chạy song song với đo rêu](lib/ui/dieu_huong_ung_dung.dart#L542) trong `dieu_huong_ung_dung.dart`, dòng 542
- [Chọn chu kỳ theo người](lib/data/history/du_lieu_lich_su.dart#L65) trong `du_lieu_lich_su.dart`, dòng 65
- [Nội dung câu hỏi](lib/data/bang_hoi_va_trong_so.dart#L6) trong `bang_hoi_va_trong_so.dart`, dòng 6
- [Điều kiện phân nhánh](lib/data/bang_hoi/phan_nhanh.dart#L42) trong `phan_nhanh.dart`, dòng 42
- [Tính điểm câu trả lời](lib/data/bang_hoi/tinh_diem_cau_tra_loi.dart#L1) trong `tinh_diem_cau_tra_loi.dart`, dòng 1

## 9. Đánh giá và trả kết quả (slide 3, 10, 17)

Đánh giá đầy đủ kết hợp câu trả lời với độ phủ rêu ở một phần ba sau. Lượt theo dõi so sánh tiến triển và không tạo tổng điểm mới. Ứng dụng lưu kết quả theo từng người.

- [Chọn loại đánh giá](lib/engine/tinh_diem_va_tu_van.dart#L12) trong `tinh_diem_va_tu_van.dart`, dòng 12
- [Đánh giá đầy đủ](lib/engine/danh_gia/danh_gia_day_du.dart#L4) trong `danh_gia_day_du.dart`, dòng 4
- [Theo dõi tiến triển](lib/engine/danh_gia/theo_doi_tien_trien.dart#L5) trong `theo_doi_tien_trien.dart`, dòng 5
- [Lưu lịch sử](lib/data/history/kho_lich_su.dart#L32) trong `kho_lich_su.dart`, dòng 32
- [Hiển thị kết quả](lib/ui/man_hinh_ket_qua.dart#L18) trong `man_hinh_ket_qua.dart`, dòng 18

## 10. Điều phối và kiểm thử (slide 4–10)

Các lớp điều phối chọn nhánh ONNX hoặc LiteRT, dùng lại mặt nạ đã có và chuyển kết quả giữa các khối. Kiểm thử giả lập kênh Android kiểm tra thứ tự gọi mô hình.

- [Chọn nhánh và mô hình](lib/engine/vision/chay_mo_hinh_onnx.dart#L262) trong `chay_mo_hinh_onnx.dart`, dòng 262
- [Luồng LiteRT](lib/engine/vision/phan_vung_litert_mobilesam.dart#L11) trong `phan_vung_litert_mobilesam.dart`, dòng 11
- [Kênh Android](lib/engine/vision/kenh_litert.dart#L4) trong `kenh_litert.dart`, dòng 4
- [Kiểm thử các nhánh](test/khoi_kien_truc_thi_giac_test.dart#L9) trong `khoi_kien_truc_thi_giac_test.dart`, dòng 9
- [Kiểm thử chụp tự động](test/quet_luoi_truc_tiep_test.dart#L11) trong `quet_luoi_truc_tiep_test.dart`, dòng 11
- [Kiểm thử điều phối camera](test/quet_khung_hinh_test.dart#L8) trong `quet_khung_hinh_test.dart`, dòng 8
- [Kiểm thử sáu vùng](test/chia_vung_luoi_test.dart#L8) trong `chia_vung_luoi_test.dart`, dòng 8
- [Kiểm thử bảng hỏi](test/bang_hoi_theo_lan_danh_gia_test.dart#L80) trong `bang_hoi_theo_lan_danh_gia_test.dart`, dòng 80

## Kiểm thử từ thư mục App

Chạy trên dự án Flutter có đủ phụ thuộc và tài nguyên.

```sh
flutter analyze --no-pub
flutter test --no-pub test/quet_khung_hinh_test.dart
flutter test --no-pub test/khoi_kien_truc_thi_giac_test.dart
flutter test --no-pub
```

Bài kiểm thử giả lập sử dụng ảnh tổng hợp và kênh LiteRT mô phỏng. Độ trễ, khả năng lấy nét và hành vi màn trập vẫn cần đo trên điện thoại.
