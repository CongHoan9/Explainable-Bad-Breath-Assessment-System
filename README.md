# BreathCare AI

BreathCare dùng ảnh lưỡi và câu trả lời để tính điểm sàng lọc, giải thích kết quả và theo dõi từng người qua các lần đánh giá.

## Tra nhanh theo việc cần làm

| Muốn sửa | Mở tệp | Tìm trong mã |
|---|---|---|
| Thay đổi nội dung, đáp án hoặc câu hỏi bị ẩn | [Bảng hỏi và trọng số](lib/data/bang_hoi_va_trong_so.dart) | `questions`, `followUpQuestions`, `visible` |
| Đổi cách tính điểm hoặc lời khuyên | [Điểm từng nhóm](lib/data/bang_hoi_va_trong_so.dart) · [Tổng hợp kết quả](lib/engine/tinh_diem_va_tu_van.dart) | `points`, `initial`, `followUp` |
| Đổi thời gian tự chụp | [Quét lưỡi trực tiếp](lib/engine/vision/quet_luoi_truc_tiep.dart) | `LiveTongueGate.holdDuration` và `_minimumSamples` |
| Sửa màu khung hoặc hướng dẫn chụp | [Camera](lib/ui/man_hinh_chup_anh.dart) · [Trạng thái nhận diện](lib/engine/vision/quet_luoi_truc_tiep.dart) | `LiveTongueStatus` |
| Sửa điều kiện nhận hoặc yêu cầu chụp lại ảnh | [Đánh giá sau chụp](lib/engine/vision/danh_gia_anh_sau_chup_onnx.dart) | `OnnxTonguePostCaptureEvaluator` |
| Đổi chu kỳ đánh giá | [Dữ liệu lịch sử](lib/data/history/du_lieu_lich_su.dart) | `QuestionnaireCycle.lengthDays` |
| Sửa bản dịch | [Tiếng Việt](lib/l10n/app_vi.arb) · [Tiếng Anh](lib/l10n/app_en.arb) | Giữ cùng khóa và tham số ở cả hai tệp. Mở đầu lời yêu cầu tiếng Anh bằng “Please”. |

## Luồng xử lý

1. [Khởi động](lib/main.dart) khôi phục phiên và cài đặt. [Điều hướng](lib/ui/dieu_huong_ung_dung.dart) quản lý màn hình và trạng thái của lượt đánh giá.
2. [Camera](lib/ui/man_hinh_chup_anh.dart) nhận ảnh chụp hoặc ảnh đã chọn. Chế độ tự chụp cần lưỡi ổn định ít nhất 0,5 giây và đủ 4 mẫu. Ảnh sau chụp còn qua bước kiểm tra chất lượng.
3. [Chu kỳ theo người](lib/data/history/du_lieu_lich_su.dart) quyết định dùng bảng đầu kỳ hay theo dõi. Trong chu kỳ 15 ngày, lượt đầu có 11–14 câu và lượt theo dõi có 10–12 câu tùy câu trả lời. [Màn hình bảng hỏi](lib/ui/man_hinh_bang_hoi.dart) xóa câu trả lời của mục vừa ẩn.
4. [Bộ tính điểm](lib/engine/tinh_diem_va_tu_van.dart) tổng hợp tối đa 45 điểm trong miệng, 20 điểm ngoài miệng và 35 điểm ảnh cho lượt đầu. Lượt theo dõi so sánh diễn biến và không tạo tổng điểm mới.
5. [Kho lịch sử](lib/data/history/kho_lich_su.dart) lưu kết quả theo người. [Màn hình kết quả](lib/ui/man_hinh_ket_qua.dart) hiển thị phân tích và mở [tư vấn](lib/ui/man_hinh_tu_van.dart).

## Cách đọc danh mục

Các liên kết mở tệp theo tên mới. Cột cuối giúp tra tên trong tài liệu và phiên bản cũ. Tên tệp dùng tiếng Việt không dấu, ngăn cách bằng dấu gạch dưới. Tên lớp Dart, mã câu hỏi, tên mô hình và thư mục giữ nguyên. `main.dart` là điểm vào mặc định của Flutter, còn hậu tố `_test.dart` giúp phát hiện kiểm thử tự động.

Khi chỉnh bảng hỏi đang hiển thị, hãy sửa `WeightedQuestionnaire` trong [bảng hỏi và trọng số](lib/data/bang_hoi_va_trong_so.dart). [Gói JSON](assets/questionnaire_pack.json) phục vụ bộ đọc câu hỏi riêng. Giữ mã như `BC_Q16` khi thay đổi thứ tự để các quy tắc và lịch sử vẫn nhận đúng câu.

## Khởi động · `lib/`

| Tệp hiện tại | Chức năng | Tên cũ |
|---|---|---|
| [main.dart](lib/main.dart) | Khởi động ứng dụng, khôi phục tài khoản và cài đặt, đăng ký bộ phân tích ảnh. | Giữ nguyên |

## Màn hình và điều hướng · `lib/ui/`

| Tệp hiện tại | Chức năng | Tên cũ |
|---|---|---|
| [man_hinh_tai_khoan.dart](lib/ui/man_hinh_tai_khoan.dart) | Hiển thị tài khoản và các thao tác quản lý tài khoản. | `breath_care_account_screen.dart` |
| [dieu_huong_ung_dung.dart](lib/ui/dieu_huong_ung_dung.dart) | Điều phối màn hình, chọn bộ câu hỏi, nhận ảnh, chấm điểm và lưu kết quả. | `breath_care_app_navigation.dart` |
| [man_hinh_chup_anh.dart](lib/ui/man_hinh_chup_anh.dart) | Điều khiển camera, chọn ảnh và hiển thị hướng dẫn theo màu khung. | `breath_care_camera_screen.dart` |
| [lich_cham_soc.dart](lib/ui/lich_cham_soc.dart) | Xem lịch hẹn và hoạt động chăm sóc theo ngày. | `breath_care_care_calendar.dart` |
| [man_hinh_tu_van.dart](lib/ui/man_hinh_tu_van.dart) | Trao đổi theo chủ đề, đính kèm kết quả và soạn nội dung gửi bác sĩ. | `breath_care_consultation_screen.dart` |
| [man_hinh_lich_su.dart](lib/ui/man_hinh_lich_su.dart) | Lọc, xem lại và so sánh các lần đánh giá. | `breath_care_history_screen.dart` |
| [trang_chu.dart](lib/ui/trang_chu.dart) | Hiển thị trang chủ và các lối vào chức năng chính. | `breath_care_home_screen.dart` |
| [bieu_tuong.dart](lib/ui/bieu_tuong.dart) | Tập hợp biểu tượng dùng chung trong ứng dụng. | `breath_care_icons.dart` |
| [cai_dat_ca_nhan_va_gia_dinh.dart](lib/ui/cai_dat_ca_nhan_va_gia_dinh.dart) | Sửa thông tin liên hệ và quản lý danh sách người thân. | `breath_care_identity_settings.dart` |
| [man_hinh_thong_bao.dart](lib/ui/man_hinh_thong_bao.dart) | Hiển thị thông báo theo nhóm và mở nội dung liên quan. | `breath_care_notifications_screen.dart` |
| [chon_nguoi_duoc_danh_gia.dart](lib/ui/chon_nguoi_duoc_danh_gia.dart) | Chọn người có ảnh được phân tích trước khi đánh giá. | `breath_care_person_screen.dart` |
| [man_hinh_ho_so.dart](lib/ui/man_hinh_ho_so.dart) | Quản lý hồ sơ, hoạt động chăm sóc, lịch nhắc và lối vào cài đặt. | `breath_care_profile_screen.dart` |
| [man_hinh_bang_hoi.dart](lib/ui/man_hinh_bang_hoi.dart) | Hiển thị câu hỏi, kiểm tra lựa chọn, loại đáp án đã ẩn và tổng hợp trước khi gửi. | `breath_care_quiz_screen.dart` |
| [man_hinh_dang_ky.dart](lib/ui/man_hinh_dang_ky.dart) | Nhập và kiểm tra thông tin tạo tài khoản. | `breath_care_registration_screen.dart` |
| [man_hinh_ket_qua.dart](lib/ui/man_hinh_ket_qua.dart) | Trình bày ảnh phân tích, điểm, giải thích và đề xuất chăm sóc. | `breath_care_result_screen.dart` |
| [cai_dat_ung_dung.dart](lib/ui/cai_dat_ung_dung.dart) | Điều chỉnh ngôn ngữ, cỡ chữ và tùy chọn thông báo. | `breath_care_settings_screen.dart` |
| [man_hinh_dang_nhap.dart](lib/ui/man_hinh_dang_nhap.dart) | Đăng nhập bằng tài khoản đã tạo hoặc Google. | `breath_care_sign_in_screen.dart` |
| [man_hinh_chao.dart](lib/ui/man_hinh_chao.dart) | Hiển thị màn hình khởi động, giới thiệu và lựa chọn đăng nhập. | `breath_care_welcome_screens.dart` |

## Thành phần dùng chung · `lib/ui/components/`

| Tệp hiện tại | Chức năng | Tên cũ |
|---|---|---|
| [noi_dung_hien_thi_danh_gia.dart](lib/ui/components/noi_dung_hien_thi_danh_gia.dart) | Chuẩn bị nội dung đánh giá dùng chung cho giao diện. | `assessment_display_text.dart` |
| [dong_ho_chai_rang.dart](lib/ui/components/dong_ho_chai_rang.dart) | Hiển thị bộ đếm thời gian chải răng. | `brushing_timer_dialog.dart` |
| [lop_huong_dan.dart](lib/ui/components/lop_huong_dan.dart) | Làm nổi bật từng nút và hiển thị hướng dẫn thao tác. | `guided_tour_overlay.dart` |
| [hieu_ung_mo_man_hinh.dart](lib/ui/components/hieu_ung_mo_man_hinh.dart) | Tạo hiệu ứng khi nội dung mới xuất hiện. | `screen_entrance.dart` |
| [lop_phu_phan_tich_luoi.dart](lib/ui/components/lop_phu_phan_tich_luoi.dart) | Vẽ lớp phân tích lên ảnh lưỡi. | `tongue_analyzed_canvas_overlay.dart` |
| [trinh_xem_anh_luoi.dart](lib/ui/components/trinh_xem_anh_luoi.dart) | Xem ảnh, phóng to và điều chỉnh các lớp hiển thị. | `tongue_image_viewer.dart` |
| [duong_vien_luoi.dart](lib/ui/components/duong_vien_luoi.dart) | Dựng đường bao lưỡi để vẽ trên ảnh. | `tongue_outline_path.dart` |

## Chủ đề · `lib/ui/theme/`

| Tệp hiện tại | Chức năng | Tên cũ |
|---|---|---|
| [giao_dien_chung.dart](lib/ui/theme/giao_dien_chung.dart) | Quy định màu, kiểu chữ và chủ đề dùng chung. | `breath_care_theme.dart` |

## Ngôn ngữ · `lib/l10n/`

| Tệp hiện tại | Chức năng | Tên cũ |
|---|---|---|
| [ngon_ngu.dart](lib/l10n/ngon_ngu.dart) | Chọn và chuyển ngôn ngữ giao diện, tra cứu bản dịch và thay tham số. | `language.dart` |

## Nguồn dữ liệu và tài khoản · `lib/data/`

| Tệp hiện tại | Chức năng | Tên cũ |
|---|---|---|
| [dich_vu_thong_bao.dart](lib/data/dich_vu_thong_bao.dart) | Đồng bộ lời nhắc, ngôn ngữ, tùy chọn và trạng thái đã đọc với Android. | `care_notification_service.dart` |
| [dang_nhap_google.dart](lib/data/dang_nhap_google.dart) | Nhận thông tin tài khoản từ Google và xử lý lỗi đăng nhập. | `google_account_provider.dart` |
| [kho_tai_khoan.dart](lib/data/kho_tai_khoan.dart) | Quản lý tài khoản cục bộ và khôi phục phiên đăng nhập. | `local_account_repository.dart` |
| [bo_nho_anh_tam.dart](lib/data/bo_nho_anh_tam.dart) | Dọn ảnh tạm khi thao tác chọn ảnh bị gián đoạn. | `picked_photo_cache.dart` |
| [doc_goi_cau_hoi.dart](lib/data/doc_goi_cau_hoi.dart) | Đọc và kiểm tra cấu trúc gói câu hỏi JSON. | `question_pack_loader.dart` |
| [kho_cau_hoi.dart](lib/data/kho_cau_hoi.dart) | Cung cấp dữ liệu bảng hỏi theo định dạng gói JSON và dữ liệu dự phòng. | `questionnaire_repository.dart` |
| [trang_thai_huong_dan.dart](lib/data/trang_thai_huong_dan.dart) | Ghi nhớ người dùng đã xem hay bỏ qua hướng dẫn. | `user_guide_preferences.dart` |
| [bang_hoi_va_trong_so.dart](lib/data/bang_hoi_va_trong_so.dart) | Định nghĩa hai bộ câu hỏi, đáp án, điều kiện ẩn hiện và điểm từng nhóm. | `weighted_questionnaire.dart` |

## Cơ sở dữ liệu và lịch chăm sóc · `lib/data/database/`

| Tệp hiện tại | Chức năng | Tên cũ |
|---|---|---|
| [co_so_du_lieu.dart](lib/data/database/co_so_du_lieu.dart) | Mở SQLite và chuyển vùng dữ liệu theo tài khoản. | `breath_care_database.dart` |
| [luoc_do_du_lieu.dart](lib/data/database/luoc_do_du_lieu.dart) | Khai báo bảng, chỉ mục và các bước nâng cấp SQLite. | `breath_care_schema.dart` |
| [kho_lich_cham_soc.dart](lib/data/database/kho_lich_cham_soc.dart) | Đọc và lưu hồ sơ, lịch nhắc, hoạt động và lịch hẹn. | `care_schedule_repository.dart` |
| [du_lieu_cham_soc.dart](lib/data/database/du_lieu_cham_soc.dart) | Định nghĩa hồ sơ, lời nhắc, nhật ký và thống kê chăm sóc. | `care_tracking_models.dart` |
| [ma_hoa_du_lieu_cuc_bo.dart](lib/data/database/ma_hoa_du_lieu_cuc_bo.dart) | Mã hóa và giải mã các trường dữ liệu lưu trên máy. | `local_payload_cipher.dart` |

## Lịch sử và chu kỳ · `lib/data/history/`

| Tệp hiện tại | Chức năng | Tên cũ |
|---|---|---|
| [du_lieu_lich_su.dart](lib/data/history/du_lieu_lich_su.dart) | Định nghĩa bản tóm tắt, ảnh, bộ lọc và chu kỳ đánh giá 15 ngày theo từng người. | `assessment_history_models.dart` |
| [kho_lich_su.dart](lib/data/history/kho_lich_su.dart) | Lưu và đọc kết quả, câu trả lời, ảnh và lớp phủ phân tích. | `assessment_history_repository.dart` |

## Kiểu dữ liệu nghiệp vụ · `lib/model/`

| Tệp hiện tại | Chức năng | Tên cũ |
|---|---|---|
| [nguoi_duoc_danh_gia.dart](lib/model/nguoi_duoc_danh_gia.dart) | Nhận diện người được đánh giá để tách lịch sử từng người. | `assessment_person.dart` |
| [hien_thi_do_phu_reu.dart](lib/model/hien_thi_do_phu_reu.dart) | Định dạng tỷ lệ phủ rêu để hiển thị. | `coating_coverage_display.dart` |
| [du_lieu_bang_hoi.dart](lib/model/du_lieu_bang_hoi.dart) | Định nghĩa câu hỏi, lựa chọn, quy tắc hợp lệ và cấu trúc kết quả đánh giá. | `questionnaire_models.dart` |
| [du_lieu_mau_reu_luoi.dart](lib/model/du_lieu_mau_reu_luoi.dart) | Biểu diễn màu rêu và nhãn hiển thị. | `tongue_coating_color.dart` |

## Đánh giá và tư vấn · `lib/engine/`

| Tệp hiện tại | Chức năng | Tên cũ |
|---|---|---|
| [giao_dien_bo_phan_tich.dart](lib/engine/giao_dien_bo_phan_tich.dart) | Khai báo các bộ phân tích và nơi đăng ký bộ phân tích đang dùng. | `ai_interfaces.dart` |
| [tien_xu_ly_anh_dau_vao.dart](lib/engine/tien_xu_ly_anh_dau_vao.dart) | Chuẩn bị ảnh đầu vào cho mô hình phân tích. | `clinical_image_preprocessor.dart` |
| [danh_gia_nhanh_chat_luong_anh.dart](lib/engine/danh_gia_nhanh_chat_luong_anh.dart) | Kiểm tra hướng, vị trí và độ đầy đủ của lưỡi trong khung. | `lightweight_tongue_quality_model.dart` |
| [tinh_diem_va_tu_van.dart](lib/engine/tinh_diem_va_tu_van.dart) | Tổng hợp điểm, giải thích và chọn lời khuyên cho lần đầu hoặc lần theo dõi. | `weighted_assessment.dart` |

## Nhận diện và xử lý ảnh lưỡi · `lib/engine/vision/`

| Tệp hiện tại | Chức năng | Tên cũ |
|---|---|---|
| [diem_goi_y_reu_luoi_litert.dart](lib/engine/vision/diem_goi_y_reu_luoi_litert.dart) | Tạo điểm gợi ý để phân vùng rêu lưỡi. | `litert_coating_prompts.dart` |
| [phan_vung_litert_mobilesam.dart](lib/engine/vision/phan_vung_litert_mobilesam.dart) | Chạy chuỗi phân tích ảnh bằng LiteRT và MobileSAM. | `litert_mobilesam_pipeline.dart` |
| [quet_luoi_truc_tiep.dart](lib/engine/vision/quet_luoi_truc_tiep.dart) | Xác định trạng thái khung hình và thời gian giữ ổn định trước khi tự chụp. | `live_tongue_scan.dart` |
| [ghi_mat_na_png.dart](lib/engine/vision/ghi_mat_na_png.dart) | Chuyển mặt nạ phân vùng thành ảnh PNG. | `mask_png_writer.dart` |
| [kiem_tra_goi_mo_hinh.dart](lib/engine/vision/kiem_tra_goi_mo_hinh.dart) | Kiểm tra nguồn nhãn được phép dùng cho từng bước phân tích. | `model_bundle_policy.dart` |
| [chay_mo_hinh_onnx.dart](lib/engine/vision/chay_mo_hinh_onnx.dart) | Gửi tensor qua kênh Android, nạp mô hình và quản lý bộ chạy dự phòng. | `onnx_tensor_runner.dart` |
| [danh_gia_anh_sau_chup_onnx.dart](lib/engine/vision/danh_gia_anh_sau_chup_onnx.dart) | Kiểm tra ảnh sau chụp và tạo kết quả nhận diện để người dùng xác nhận. | `onnx_tongue_post_capture_evaluator.dart` |
| [do_day_reu_theo_vung.dart](lib/engine/vision/do_day_reu_theo_vung.dart) | Đánh giá độ dày rêu trên từng vùng lưỡi đủ điều kiện. | `regional_coating_thickness.dart` |
| [quy_trinh_phan_tich_luoi.dart](lib/engine/vision/quy_trinh_phan_tich_luoi.dart) | Phối hợp các bước nhận diện, kiểm tra và phân vùng lưỡi. | `three_model_tongue_pipeline.dart` |
| [dau_vao_mau_reu_luoi.dart](lib/engine/vision/dau_vao_mau_reu_luoi.dart) | Chuẩn bị dữ liệu ảnh cho bộ phân loại màu rêu. | `tongue_coating_color_input.dart` |
| [phan_loai_mau_reu_luoi.dart](lib/engine/vision/phan_loai_mau_reu_luoi.dart) | Chạy mô hình phân loại màu rêu và đọc kết quả. | `tongue_coating_color_model.dart` |
| [hinh_hoc_luoi.dart](lib/engine/vision/hinh_hoc_luoi.dart) | Tính tọa độ, mốc và các vùng trên lưỡi. | `tongue_geometry.dart` |
| [hien_thi_mat_na_luoi.dart](lib/engine/vision/hien_thi_mat_na_luoi.dart) | Tạo lớp phủ trực quan từ mặt nạ lưỡi và rêu. | `tongue_mask_visualizer.dart` |
| [bo_chuyen_doi_mo_hinh_luoi.dart](lib/engine/vision/bo_chuyen_doi_mo_hinh_luoi.dart) | Chuyển đổi giữa dữ liệu của mô hình và các kiểu dữ liệu phân tích. | `tongue_model_adapters.dart` |
| [xem_truoc_anh_luoi.dart](lib/engine/vision/xem_truoc_anh_luoi.dart) | Chuẩn bị ảnh xem trước khi xác nhận. | `tongue_photo_preview.dart` |
| [can_chinh_anh_luoi.dart](lib/engine/vision/can_chinh_anh_luoi.dart) | Căn ảnh và lớp phủ theo hướng dọc của lưỡi. | `tongue_portrait.dart` |
| [tien_xu_ly_anh_thi_giac.dart](lib/engine/vision/tien_xu_ly_anh_thi_giac.dart) | Chuyển kích thước và chuẩn hóa dữ liệu ảnh cho các bước thị giác. | `vision_preprocessing.dart` |
| [kieu_du_lieu_thi_giac.dart](lib/engine/vision/kieu_du_lieu_thi_giac.dart) | Khai báo ảnh RGB, tensor, khung phát hiện, mặt nạ và kết quả phân vùng. | `vision_types.dart` |

## Kiểm thử tự động · `test/`

| Tệp hiện tại | Chức năng | Tên cũ |
|---|---|---|
| [lich_su_theo_nguoi_test.dart](test/lich_su_theo_nguoi_test.dart) | Phân tách lịch sử và khôi phục ảnh theo người. | `assessment_history_identity_test.dart` |
| [quy_trinh_nghiep_vu_test.dart](test/quy_trinh_nghiep_vu_test.dart) | Kiểm tra luồng nghiệp vụ qua nhiều bước. | `breath_care_business_workflow_test.dart` |
| [co_so_du_lieu_sqlite_test.dart](test/co_so_du_lieu_sqlite_test.dart) | Kiểm tra lưu trữ trên SQLite. | `breath_care_sqlite_database_test.dart` |
| [thong_bao_cham_soc_test.dart](test/thong_bao_cham_soc_test.dart) | Kiểm tra đồng bộ lịch nhắc và hộp thông báo. | `care_notifications_test.dart` |
| [lop_phu_reu_luoi_test.dart](test/lop_phu_reu_luoi_test.dart) | Kiểm tra cách vẽ và bật tắt lớp phủ. | `coating_overlay_test.dart` |
| [thanh_dieu_huong_noi_test.dart](test/thanh_dieu_huong_noi_test.dart) | Kiểm tra thanh điều hướng nổi. | `floating_navigation_test.dart` |
| [ngon_ngu_test.dart](test/ngon_ngu_test.dart) | Kiểm tra bản dịch, lưu lựa chọn và đổi ngôn ngữ khi trả lời. | `language_test.dart` |
| [quet_luoi_truc_tiep_test.dart](test/quet_luoi_truc_tiep_test.dart) | Kiểm tra trạng thái nhận diện và điều kiện tự chụp. | `live_tongue_scan_test.dart` |
| [do_day_reu_theo_vung_test.dart](test/do_day_reu_theo_vung_test.dart) | Kiểm tra phân loại độ dày theo vùng. | `regional_coating_thickness_test.dart` |
| [mau_reu_luoi_test.dart](test/mau_reu_luoi_test.dart) | Kiểm tra đầu vào, phân loại và hiển thị màu rêu. | `tongue_coating_color_test.dart` |
| [duong_vien_luoi_test.dart](test/duong_vien_luoi_test.dart) | Kiểm tra đường bao và các trường hợp biên. | `tongue_outline_path_test.dart` |
| [can_chinh_anh_luoi_test.dart](test/can_chinh_anh_luoi_test.dart) | Kiểm tra xoay ảnh cùng lớp phủ. | `tongue_portrait_test.dart` |
| [chia_vung_luoi_test.dart](test/chia_vung_luoi_test.dart) | Kiểm tra cách chia lưỡi theo lưới hình chữ nhật. | `tongue_rectangular_partition_test.dart` |
| [huong_dan_nguoi_dung_test.dart](test/huong_dan_nguoi_dung_test.dart) | Kiểm tra giới thiệu và hướng dẫn lần đầu. | `user_guide_test.dart` |
| [bang_hoi_theo_lan_danh_gia_test.dart](test/bang_hoi_theo_lan_danh_gia_test.dart) | Kiểm tra chu kỳ, ẩn hiện câu, gửi đáp án và đối chiếu lịch sử. | `visit_questionnaire_test.dart` |
| [tinh_diem_va_tu_van_test.dart](test/tinh_diem_va_tu_van_test.dart) | Kiểm tra trọng số, tổng điểm và nhánh tư vấn. | `weighted_assessment_test.dart` |
| [giao_dien_ung_dung_test.dart](test/giao_dien_ung_dung_test.dart) | Kiểm tra thao tác giao diện và điều hướng chính. | `widget_test.dart` |

## Công cụ kiểm tra Android · `tool/`

| Tệp hiện tại | Chức năng | Tên cũ |
|---|---|---|
| [kiem_tra_mau_reu_android.dart](tool/kiem_tra_mau_reu_android.dart) | Đối chiếu kết quả màu rêu trên Android. | `check_coating_color_android.dart` |
| [kiem_tra_gioi_thieu_android.py](tool/kiem_tra_gioi_thieu_android.py) | Kiểm tra luồng giới thiệu trên máy ảo Android dùng riêng cho kiểm thử. | `verify_onboarding_android.py` |

## Cấu hình và tài nguyên

| Thành phần | Vai trò |
|---|---|
| [pubspec.yaml](pubspec.yaml) và [pubspec.lock](pubspec.lock) | Khai báo phiên bản, phụ thuộc, tài nguyên đóng gói và phiên bản thư viện đã giải quyết. |
| [analysis_options.yaml](analysis_options.yaml) | Quy tắc phân tích tĩnh Dart. |
| [assets/models](assets/models/) | Mô hình và cấu hình. Bắt đầu từ [cấu hình ONNX](assets/models/tongue_pipeline.json) và [danh mục LiteRT](assets/models/litert/manifest.json). |
| [assets/images](assets/images/) | Biểu tượng, ảnh ví dụ và hình hướng dẫn. |
| [test/fixtures](test/fixtures/) | Dữ liệu đối chiếu dùng trong kiểm thử màu rêu. |
| [Android](android/app/src/main/kotlin/com/example/mobileapp/mobileapp/) | `MainActivity.kt` kết nối Flutter với Android. `LiteRtTongueRuntime.kt` chạy LiteRT. `TongueImageSaver.kt` lưu và chia sẻ ảnh. `CareReminderNotifications.kt` xử lý lịch nhắc. |
| [ios](ios/), [web](web/), [windows](windows/) | Khung dự án cho các nền tảng khác. Các chức năng có kênh Android cần được kiểm tra riêng khi chuyển nền tảng. |
| `model new/`, `tongue_train/`, `train_data/` | Mã, kết quả và dữ liệu huấn luyện trong bản làm việc cục bộ. Các thư mục này có thể vắng mặt trong bản chỉ chứa mã ứng dụng. |
| `docs/` | Tài liệu cục bộ theo từng phiên bản. Số câu trong tài liệu cũ có thể khác bảng hỏi hiện hành. |

## Chạy và kiểm tra

Mở terminal tại thư mục chứa `pubspec.yaml`. Dùng Flutter có Dart tương thích với phiên bản SDK ghi trong tệp này. Để chạy trên Android, cần Android SDK và thiết bị hoặc máy ảo.

```sh
flutter pub get
flutter analyze lib test tool
flutter test
flutter run
```

Để kiểm tra riêng phần bảng hỏi và tính điểm, chạy lệnh sau.

```sh
flutter test test/bang_hoi_theo_lan_danh_gia_test.dart test/tinh_diem_va_tu_van_test.dart
```

Để tạo APK ARM64 từ tài nguyên đang có trong dự án, chạy lệnh sau.

```sh
flutter build apk --release --target-platform android-arm64 --split-per-abi
```

APK nằm ở `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`. Cấu hình Android hiện dùng khóa debug để ký bản release thử nghiệm. Lệnh này đóng gói các mô hình hiện có, không tự lượng tử hóa trọng số.
