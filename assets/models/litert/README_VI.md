# Gói LiteRT cho IQA, phát hiện lưỡi và phân vùng rêu

| Tác vụ | Tệp và thứ tự chạy | Đầu ra |
|---|---|---|
| IQA | iqa.tflite | 8 logit chất lượng ảnh |
| Tongue detect | encoder.tflite → tongue.tflite | Bản đồ xác suất lưỡi |
| Coating detect | encoder.tflite → decoder.tflite | Các mặt nạ rêu đề xuất và điểm của từng mặt nạ |

Tongue detect nhận ảnh đầy đủ. Coating detect dùng ảnh vùng lưỡi và các điểm hoặc hộp gợi ý. Khi tự động xử lý ảnh đầy đủ, chạy tongue detect để lấy vùng lưỡi, sinh prompt rồi chạy coating detect. Encoder chỉ có một bản trong ZIP. Có thể tái sử dụng cùng một interpreter để mã hóa ảnh đầy đủ và ảnh vùng lưỡi ở hai lượt.


Bốn tệp mô hình chiếm 19.728.912 byte (19,73 MB tính theo hệ thập phân). Bản thử nghiệm dùng trọng số nén bằng bảng tra 8 bit, kết hợp lưu FP16 cho một số hằng nhỏ. Các đầu vào, đầu ra và phép tính suy luận dùng FP32. Decoder rêu dùng trọng số MobileSAM tiền huấn luyện.

## Nội dung

| Tệp | Vai trò |
|---|---|
| models/iqa.tflite | MobileNetV3-Small đánh giá chất lượng ảnh |
| models/encoder.tflite | TinyViT trích xuất đặc trưng, dùng chung hai lượt |
| models/tongue.tflite | Đầu MobileSAMv2 tạo mặt nạ toàn bộ lưỡi |
| models/decoder.tflite | Bộ mã hóa prompt và bộ giải mã mặt nạ của MobileSAM |

manifest.json ghi tên tensor, kiểu dữ liệu, kích thước và SHA-256. Trong bảng kích thước, -1 là chiều động. config.json ghi cấu hình sinh prompt và lọc rêu của pipeline Python. Thư mục validation chứa kết quả từng mô hình và ba ca kiểm tra nối tiếp bằng ảnh thật dưới dạng bảng và JSON. Giấy phép của MobileSAM nằm trong licenses/.

## Kiểm tra gói trên máy tính

Giải nén, mở terminal trong thư mục gói và chạy hai lệnh sau trong môi trường Python 3.12.

~~~powershell
py -3.12 -m pip install -r requirements.txt
py -3.12 smoke_test.py
py -3.12 smoke_test.py --task iqa
py -3.12 smoke_test.py --task tongue_detect
py -3.12 smoke_test.py --task coating_detect
~~~

Script kiểm SHA-256, tải từng graph và chạy IQA, encoder, đầu phân vùng lưỡi và decoder với dữ liệu tổng hợp. Chế độ mặc định kiểm tra bốn graph với một embedding tổng hợp dùng chung. Chọn --task để chạy kiểm tra riêng từng tác vụ. Kết quả chỉ xác nhận mô hình nạp được và tensor đầu ra hữu hạn. 

## Đưa vào pipeline ảnh thật

1. Chạy IQA với ảnh RGB dạng NHWC, letterbox giữa nền đen 224 × 224. Chia RGB cho 255 rồi chuẩn hóa theo mean (0,485, 0,456, 0,406) và std (0,229, 0,224, 0,225). Áp sigmoid riêng từng logit. Thứ tự là no_tongue, incomplete_tongue, tilted_image, occluded, blurred, underexposed, overexposed, good_quality.
2. Với ảnh đầy đủ, letterbox giữa nền đen 1024 × 1024, dùng INTER_AREA, rồi chuẩn hóa như IQA. Encoder trả embedding NCHW. Chuyển sang NHWC trước khi đưa vào đầu phân vùng lưỡi. Dùng ngưỡng 0,4 trong vùng hợp lệ, lấy thành phần liên thông lớn nhất, rồi chiếu mặt nạ trở về ảnh gốc.
3. Cắt vùng lưỡi có thêm lề 6%, tối thiểu 4 pixel. Sinh prompt từ CIELAB và K-Means, đồng thời đánh dấu vùng nghi phản quang. Khi mã hóa vùng cắt, đưa cạnh dài về 1024, chuẩn hóa RGB với mean [123.675, 116.28, 103.53] và std [58.395, 57.12, 57.375] theo thang 0–255, rồi đệm số 0 bên phải và dưới. Tọa độ (x, y) được nhân theo tỉ lệ từ vùng cắt sang ảnh đã đổi kích thước, trước khi đưa vào coords dạng [1, 2, N].
4. Gửi embedding vùng cắt dạng NHWC và labels dạng [1, N]. Nhãn 0 là điểm âm, 1 là điểm dương, 2 và 3 là hai góc hộp, −1 là token đệm khi thiếu hộp. Khi không dùng mặt nạ đầu vào, đặt mask_input và has_mask bằng 0. orig_size là [cao, rộng] vùng cắt. Dùng ba ứng viên đa mặt nạ, chấm điểm theo bằng chứng màu và prompt, rồi lọc phản quang và giới hạn trong mặt nạ lưỡi.

Mã tham chiếu cho ảnh thật nằm ở model/coating_sam/litert_pipeline.py và model/coating_sam/pipeline.py trong workspace.

## Giới hạn đã ghi nhận

Trong ba ảnh thử nối tiếp trên máy tính, Dice so với mặt nạ PyTorch tương ứng là 0,9512, 0,0000 và 0,9979. Ảnh thứ hai có mặt nạ rêu rỗng, với độ phủ giảm 85,07 điểm phần trăm. Khả năng chạy trên Flutter và Android vẫn cần kiểm tra. Bản nén phù hợp để thử tích hợp và đối chiếu.
