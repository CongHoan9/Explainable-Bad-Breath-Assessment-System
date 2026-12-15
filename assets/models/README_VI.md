# Gói mô hình phân tích ảnh lưỡi từ notebook hiện tại

Run `available_labels_001`. Gói này chứa ba checkpoint YOLO11n, Mobile U-Net và MobileNetV3-Small IQA tự động đang có trong báo cáo `reports/metrics/`, cùng mã suy luận độc lập. Đây là gói PyTorch để chạy trên máy tính hoặc làm nguồn cho bên tích hợp; chưa phải gói ONNX cho Android.

## Cài đặt và kiểm tra

Dùng Python 3.12. Giải nén ZIP, mở terminal trong thư mục đã giải nén:

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
python check_package.py
```

Linux hoặc macOS: kích hoạt bằng `source .venv/bin/activate`. Môi trường đã kiểm tra ghi trong `environment_tested.json`; `requirements.txt` dùng phiên bản không gắn hậu tố CUDA. Nếu cài bản CUDA, cần cặp torch/torchvision tương ứng với môi trường của bên nhận. Suy luận mặc định dùng CPU; không tải thêm pretrained weights khi nạp checkpoint.

## Chạy một ảnh mới

```powershell
python infer.py --image "duong_dan/anh_luoi.jpg" --output "ket_qua" --device cpu
```

Lệnh xuất `labels.png` (class 0/1/2), `tongue_mask.png`, `candidate_mask.png`, `overlay.png`, `coverage.csv` và `result.json`. Overlay dùng viền/chấm trắng, giữ màu ảnh gốc. Độ phủ Total luôn được tính khi mask lưỡi hợp lệ. A–F ghi `not_evaluated` nếu chưa cung cấp mốc gốc–đầu.

Để chia sáu ô A–F, cung cấp tọa độ x y của gốc và đầu lưỡi trên ảnh đã giải mã. Ví dụ lệnh sau chỉ minh họa cú pháp; phải thay bằng tọa độ đúng của ảnh:

```powershell
python infer.py --image "anh_luoi.jpg" --output "ket_qua_6_vung" --base 300 500 --tip 900 500 --device cpu
```

Cờ `--landmarks-confirmed` chỉ dùng khi người gọi đã xác minh hai mốc. Mặc định hướng chưa xác nhận. Có đủ hai mốc hợp lệ sẽ xuất thêm `regions_A_F.png`; ảnh overlay có lưới A–F không tô nền. Có thể dùng `--ignore-mask "uncertain.png"` khi so sánh với mask uncertain tham chiếu cùng kích thước. `--device cuda` hoặc `--device auto` chọn GPU; `--skip-detection` chỉ bỏ bước YOLO.

## Cách diễn giải kết quả

- YOLO và U-Net cùng chạy trên toàn ảnh; không cắt ảnh theo hộp YOLO hoặc dừng U-Net khi YOLO không phát hiện. Đây là cách giữ đúng phạm vi đánh giá của notebook hiện tại.
- Class 0: Background; class 1: Tongue Body; class 2: Color Difference Candidate. Mask lưỡi là class 1 hoặc 2.
- Độ phủ rêu ứng viên = 100 × pixel class 2 hợp lệ trong vùng / pixel lưỡi hợp lệ của vùng. Total tính từ tổng pixel, không lấy trung bình sáu tỷ lệ.
- Class 2 là nhãn khác màu tự động chưa xác nhận rêu thật. Chưa đánh giá độ chính xác lâm sàng. Có MobileNetV3 IQA huấn luyện bằng nhãn tự động yếu/lỗi tổng hợp; chưa có đánh giá IQA bằng nhãn người. Không có mô hình WTCI; không suy ra WTCI, độ dày rêu, màu rêu hay chẩn đoán từ tỷ lệ này.
- Metrics test đã lưu loại pixel uncertain tham chiếu. Với ảnh mới không có uncertain mask, tỷ lệ là trên toàn bộ mask dự đoán; không đồng nhất điều kiện với metrics test đã loại uncertain.
- Phép tính số thực CPU và CUDA có thể làm khác một số nhãn pixel sát ranh giới. Kết quả so sánh thực tế của gói ghi tại `reports/package_validation.json`; metrics chính thức vẫn là kết quả lượt đánh giá đã lưu, không thay bằng smoke test trên CPU.

## Nội dung bàn giao

`weights/` chứa ba checkpoint nguyên bản; `architectures.py` và `geometry.py` chứa kiến trúc và hình học; `infer.py` chạy suy luận; `check_package.py` kiểm tra SHA-256, nạp trọng số và chạy kiểm tra tổng hợp. `model_manifest.json` ghi hợp đồng đầu vào/đầu ra và checksum của mô hình. `reports/` chứa metrics tổng hợp và kết quả kiểm tra gói. `training_config.json` lưu cấu hình huấn luyện.

Không kèm dataset, ảnh người tham gia, cache, môi trường ảo hoặc trạng thái optimizer để tiếp tục nguyên trạng phiên huấn luyện. Các file trọng số giữ nguyên bytes so với checkpoint nguồn. Giấy phép thành phần phụ thuộc được giữ tại `licenses/`; bản sao các giấy phép này không cấp thêm quyền cho dữ liệu gốc.

Gửi nguyên file ZIP. Bên nhận có thể dùng `SHA256SUMS.txt` hoặc `python check_package.py` để kiểm tra toàn vẹn file sau giải nén.

## IQA tự động mới

`weights/mobilenet_iqa_auto.pth` có 8 đầu ra: no_tongue, incomplete_tongue, tilted_image, occluded, blurred, underexposed, overexposed, good_quality. Model chạy mặc định trong infer.py; dùng --skip-iqa để bỏ qua. Kết quả ghi ở iqa trong result.json. Đây là kết quả kiểm tra tự động, không chặn hoặc thay đổi mask U-Net. tilted_image mô tả nghiêng ảnh, chưa đánh giá tư thế giải phẫu. good_quality chỉ là đạt quy tắc tự động.

Nhãn gồm quy tắc kỹ thuật và biến thể lỗi tạo từ ảnh gốc. Biến thể cùng người/ảnh gốc không được chia sang tập khác. Quy tắc được ước lượng trên train, ngưỡng sigmoid chọn trên validation. Metrics test đo mức khớp các nhãn này; không phải độ chính xác IQA theo nhãn người. Báo cáo nằm tại reports/iqa_auto/.
