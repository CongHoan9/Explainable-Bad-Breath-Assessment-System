# BreathCare AI

BreathCare dùng ảnh lưỡi và câu trả lời để tính điểm sàng lọc, giải thích kết quả và theo dõi từng người qua các lần đánh giá.

[Luồng xử lý](#luong) · [Màn hình](#ui) · [Thành phần chung](#widgets) · [Ngôn ngữ](#lang) · [Tài khoản và bảng hỏi](#data) · [SQLite](#db) · [Lịch sử](#history) · [Tính điểm](#score) · [Xử lý ảnh](#vision) · [Kiểm thử](#tests) · [Android](#native) · [Mô hình](#models) · [Huấn luyện](#train) · [Chạy và đóng gói](#build)

## Tra nhanh theo việc cần làm

| Muốn sửa | Mở tệp | Tìm trong mã |
|---|---|---|
| Thay đổi nội dung, đáp án hoặc câu hỏi bị ẩn | [Bảng hỏi và trọng số](lib/data/bang_hoi_va_trong_so.dart) | `questions`, `followUpQuestions`, `visible` |
| Đổi cách tính điểm hoặc lời khuyên | [Điểm từng nhóm](lib/data/bang_hoi_va_trong_so.dart) · [Tổng hợp kết quả](lib/engine/tinh_diem_va_tu_van.dart) | `points`, `initial`, `followUp` |
| Đổi thời gian tự chụp | [Quét lưỡi trực tiếp](lib/engine/vision/quet_luoi_truc_tiep.dart) | `LiveTongueGate.captureTarget` và `LiveScanMode` |
| Sửa màu khung hoặc hướng dẫn chụp | [Camera](lib/ui/man_hinh_chup_anh.dart) · [Trạng thái nhận diện](lib/engine/vision/quet_luoi_truc_tiep.dart) | `CameraGuideSignal.fromScan`, `_captureMessage`, `LiveTongueStatus` |
| Sửa điều kiện nhận hoặc yêu cầu chụp lại ảnh | [Đánh giá sau chụp](lib/engine/vision/danh_gia_anh_sau_chup_onnx.dart) | `OnnxTonguePostCaptureEvaluator` |
| Đổi chu kỳ đánh giá | [Dữ liệu lịch sử](lib/data/history/du_lieu_lich_su.dart) | `QuestionnaireCycle.lengthDays` |
| Sửa bản dịch | [Tiếng Việt](lib/l10n/app_vi.arb) · [Tiếng Anh](lib/l10n/app_en.arb) · [Trung giản thể](lib/l10n/app_zh.arb) · [Tiếng Nhật](lib/l10n/app_ja.arb) · [Tiếng Hàn](lib/l10n/app_ko.arb) | Giữ cùng khóa và tham số ở cả năm tệp. Mở đầu lời yêu cầu tiếng Anh bằng “Please”. |

<a id="luong"></a>

## Luồng xử lý

1. [Khởi động](lib/main.dart) khôi phục phiên và cài đặt. [Điều hướng](lib/ui/dieu_huong_ung_dung.dart) quản lý màn hình và trạng thái của lượt đánh giá.
2. [Camera](lib/ui/man_hinh_chup_anh.dart) tự chụp khi lưỡi nằm trọn trong khung, đạt yêu cầu chất lượng và ổn định qua hai khung hình. Ứng dụng kiểm tra lại ảnh sau khi chụp. Nếu tự chụp không khả dụng, chọn **Thử lại** để mở lại camera hoặc **Tải ảnh lên** để chọn ảnh từ thư viện.
3. [Chu kỳ theo người](lib/data/history/du_lieu_lich_su.dart) quyết định dùng bảng đầu kỳ hay theo dõi. Trong chu kỳ 15 ngày, lượt đầu có 11–14 câu và lượt theo dõi có 10–12 câu tùy câu trả lời. [Màn hình bảng hỏi](lib/ui/man_hinh_bang_hoi.dart) xóa câu trả lời của mục vừa ẩn.
4. [Bộ tính điểm](lib/engine/tinh_diem_va_tu_van.dart) tổng hợp tối đa 45 điểm trong miệng, 20 điểm ngoài miệng và 35 điểm ảnh cho lượt đầu. Lượt theo dõi so sánh diễn biến và không tạo tổng điểm mới.
5. [Kho lịch sử](lib/data/history/kho_lich_su.dart) lưu kết quả theo người. [Màn hình kết quả](lib/ui/man_hinh_ket_qua.dart) hiển thị phân tích và mở [tư vấn](lib/ui/man_hinh_tu_van.dart).

### Khi ảnh bị nhận sai, nên xem bước nào?

| Hiện tượng | Điểm cần kiểm tra |
|---|---|
| Khung giữ màu trắng, chuyển vàng hoặc đỏ | [Màn hình chụp](lib/ui/man_hinh_chup_anh.dart) dùng `CameraGuideSignal.fromScan` để chọn màu. Trắng là lúc mới vào, vàng khi chưa rõ, đỏ khi thiếu lưỡi hoặc ảnh có lỗi, xanh khi nhận diện đạt điều kiện. |
| Lưỡi nằm trong khung nhưng vẫn báo lệch | [Bộ quét](lib/engine/vision/quet_luoi_truc_tiep.dart) dùng `_geometryIssue` để kiểm tra tâm lệch tối đa 15% theo mỗi trục và toàn bộ hộp bao nằm trong viền an toàn 5 pixel. |
| Khung xanh nhưng chưa tự chụp | `LiveTongueGate.check` kiểm tra độ ổn định qua hai khung hình. Ngưỡng nhận diện là 80% ở chế độ chuẩn và 70% ở chế độ nhẹ. Sau 3 lần phát hiện liên tiếp quá 50 ms, ứng dụng chuyển sang chế độ nhẹ. `confirmSurface` kiểm tra lại vùng lưỡi trước khi chụp. |
| Khung thoáng chuyển vàng rồi xanh | Khi đang theo dõi, bộ quét có thể bỏ qua một mẫu từ 65% đến dưới ngưỡng của chế độ hiện tại nếu hộp vẫn đúng khung và chồng khớp với hộp mốc ít nhất 76%. Mẫu yếu không được tính. Mẫu đạt tiếp theo phải đến trong 0,5 giây kể từ mẫu đạt gần nhất. |
| Ảnh chụp xong bị từ chối hoặc ảnh lỗi được nhận | Cả camera và thư viện đều đi qua `_runPhoto`. Xem [bộ đánh giá sau chụp](lib/engine/vision/danh_gia_anh_sau_chup_onnx.dart) rồi kiểm tra `_confirmPhoto` ở màn hình chụp. |
| Ảnh đúng nhưng lớp phủ bị lệch | Đối chiếu `project` và `inverse` trong [căn chỉnh ảnh](lib/engine/vision/can_chinh_anh_luoi.dart) với `_photoRect` trong [lớp phủ](lib/ui/components/lop_phu_phan_tich_luoi.dart). |

## Cách đọc danh mục

Mở liên kết tệp rồi dùng **Ctrl+F** tìm tên hàm, lớp hoặc thuộc tính in kiểu mã. Trong VS Code, dùng **Shift+F12** trên tên hàm để xem nơi gọi. Ví dụ, tìm `_scanFrame` trong màn hình chụp để xem cách ứng dụng nhận từng khung hình. Cột cuối giúp tra tên trong tài liệu và phiên bản cũ. Tên tệp dùng tiếng Việt không dấu, ngăn cách bằng dấu gạch dưới. Tên lớp Dart, mã câu hỏi, tên mô hình và thư mục giữ nguyên. `main.dart` là điểm vào mặc định của Flutter, còn hậu tố `_test.dart` giúp phát hiện kiểm thử tự động.

Khi chỉnh bảng hỏi đang hiển thị, hãy sửa `WeightedQuestionnaire` trong [bảng hỏi và trọng số](lib/data/bang_hoi_va_trong_so.dart). [Gói JSON](assets/questionnaire_pack.json) phục vụ bộ đọc câu hỏi riêng. Giữ mã như `BC_Q16` khi thay đổi thứ tự để các quy tắc và lịch sử vẫn nhận đúng câu.

## Khởi động · `lib/`

| Tệp hiện tại | Chức năng và cách tra mã | Tên cũ |
|---|---|---|
| [main.dart](lib/main.dart) | Khởi động ứng dụng, khôi phục tài khoản và cài đặt, đăng ký bộ phân tích ảnh.<br>`main` đăng ký bộ phân tích ảnh.<br>`_restoreSession` khôi phục phiên.<br>`_openAccountWorkspace` mở dữ liệu theo tài khoản.<br>`_changeLanguage` đổi ngôn ngữ.<br>`_updateTextSize` đổi cỡ chữ. | Giữ nguyên |

<a id="ui"></a>

## Màn hình và điều hướng · `lib/ui/`

| Tệp hiện tại | Chức năng và cách tra mã | Tên cũ |
|---|---|---|
| [man_hinh_tai_khoan.dart](lib/ui/man_hinh_tai_khoan.dart) | Hiển thị tài khoản và các thao tác quản lý tài khoản.<br>`_loadHistory` nạp lịch sử.<br>`AccountContent` dựng nội dung tài khoản. | `breath_care_account_screen.dart` |
| [dieu_huong_ung_dung.dart](lib/ui/dieu_huong_ung_dung.dart) | Điều phối màn hình, chọn bộ câu hỏi, nhận ảnh, chấm điểm và lưu kết quả.<br>`_openScreen` kiểm tra quyền truy cập màn hình.<br>`_buildNavigation` đặt thanh dưới ở Trang chủ và Cá nhân.<br>`_startCoatingAnalysis` phân tích rêu.<br>`_handleQuizComplete` kiểm tra, tính điểm và lưu lượt.<br>`_openHistoryItem` mở lại kết quả. | `breath_care_app_navigation.dart` |
| [man_hinh_chup_anh.dart](lib/ui/man_hinh_chup_anh.dart) | Điều khiển camera, chọn ảnh và hiển thị hướng dẫn theo màu khung.<br>`_openCamera` mở camera.<br>`_scanFrame` kiểm tra từng khung hình.<br>`_captureAutomatically` tự chụp.<br>`_pickImageFromGallery` nhận ảnh thư viện.<br>`_runPhoto` phân tích ảnh từ cả hai nguồn.<br>`_markAxisPoint` chỉnh trục.<br>`_confirmPhoto` xác nhận ảnh. | `breath_care_camera_screen.dart` |
| [lich_cham_soc.dart](lib/ui/lich_cham_soc.dart) | Xem lịch hẹn và hoạt động chăm sóc theo ngày.<br>`_loadAppointments` nạp lịch hẹn.<br>`_loadNotifications` đọc thông báo.<br>`_changeMonth` chuyển tháng.<br>`_edit` sửa lịch.<br>`_save` lưu.<br>`_remove` xóa. | `breath_care_care_calendar.dart` |
| [man_hinh_tu_van.dart](lib/ui/man_hinh_tu_van.dart) | Trao đổi theo chủ đề, đính kèm kết quả và soạn nội dung gửi bác sĩ.<br>`attachResult` gắn kết quả.<br>`_send` gửi trong cuộc trò chuyện.<br>`_reply` tạo phản hồi tự động.<br>`_composeDoctorNote` soạn nội dung có thể sửa trước khi chia sẻ. | `breath_care_consultation_screen.dart` |
| [man_hinh_lich_su.dart](lib/ui/man_hinh_lich_su.dart) | Lọc, xem lại và so sánh các lần đánh giá.<br>`_syncFromSqlite` đọc lại dữ liệu.<br>`_pickDates` chọn khoảng ngày.<br>`_filters` dựng bộ lọc.<br>`_openItem` xem một lượt.<br>`_confirmClearAll` xác nhận xóa. | `breath_care_history_screen.dart` |
| [trang_chu.dart](lib/ui/trang_chu.dart) | Hiển thị trang chủ và các lối vào chức năng chính.<br>`BreathCareTopBar` dựng thanh trên.<br>`BreathCareBottomNav` dựng thanh dưới.<br>`_launchQuickTimer` mở nhanh đồng hồ. | `breath_care_home_screen.dart` |
| [bieu_tuong.dart](lib/ui/bieu_tuong.dart) | Tập hợp biểu tượng dùng chung trong ứng dụng.<br>`BreathCareIconType` liệt kê loại biểu tượng.<br>`_BreathCareIconPainter` vẽ biểu tượng. | `breath_care_icons.dart` |
| [cai_dat_ca_nhan_va_gia_dinh.dart](lib/ui/cai_dat_ca_nhan_va_gia_dinh.dart) | Sửa thông tin liên hệ và quản lý danh sách người thân.<br>`_selectBirthday` chọn ngày sinh.<br>`_save` lưu hồ sơ.<br>`_edit` sửa thành viên.<br>`_remove` xóa thành viên. | `breath_care_identity_settings.dart` |
| [man_hinh_thong_bao.dart](lib/ui/man_hinh_thong_bao.dart) | Hiển thị thông báo theo nhóm và mở nội dung liên quan.<br>`_reportSection` dựng phần báo cáo.<br>`_buildSection` nhóm thông báo.<br>`_NotificationTile` hiển thị từng mục. | `breath_care_notifications_screen.dart` |
| [chon_nguoi_duoc_danh_gia.dart](lib/ui/chon_nguoi_duoc_danh_gia.dart) | Chọn người có ảnh được phân tích trước khi đánh giá.<br>`_changePerson` đổi người.<br>`_selectRelative` chọn người thân.<br>`_invalidateConfirmation` hủy xác nhận trước đó.<br>`_save` chốt lựa chọn. | `breath_care_person_screen.dart` |
| [man_hinh_ho_so.dart](lib/ui/man_hinh_ho_so.dart) | Quản lý hồ sơ, hoạt động chăm sóc, lịch nhắc và lối vào cài đặt.<br>`_loadFromCache` đọc dữ liệu tạm.<br>`_syncFromDatabase` đồng bộ hồ sơ.<br>`_toggleReminder` bật hoặc tắt nhắc nhở.<br>`_markReminderDoneToday` ghi nhận hoàn thành.<br>`_handleExportData` xuất dữ liệu. | `breath_care_profile_screen.dart` |
| [man_hinh_bang_hoi.dart](lib/ui/man_hinh_bang_hoi.dart) | Hiển thị câu hỏi, kiểm tra lựa chọn, loại đáp án đã ẩn và tổng hợp trước khi gửi.<br>`toggleSelection` cập nhật lựa chọn.<br>`_select` bỏ đáp án của câu bị ẩn.<br>`_updateDetail` lưu phần nhập thêm.<br>`_nextMissing` tìm câu còn thiếu.<br>`_canSubmit` kiểm tra đáp án và trạng thái ảnh.<br>`_submitQuiz` gửi kết quả. | `breath_care_quiz_screen.dart` |
| [man_hinh_dang_ky.dart](lib/ui/man_hinh_dang_ky.dart) | Nhập và kiểm tra thông tin tạo tài khoản.<br>`_stepFields` dựng trường nhập theo bước.<br>`_continue` chuyển tiếp.<br>`_back` quay lại. | `breath_care_registration_screen.dart` |
| [man_hinh_ket_qua.dart](lib/ui/man_hinh_ket_qua.dart) | Trình bày ảnh phân tích, điểm, giải thích và đề xuất chăm sóc.<br>`_OverviewAndSeverityTab` hiển thị tổng quan.<br>`_TongueWTCIAnalysisTab` trình bày phân tích theo vùng.<br>`_TongueHygieneGuideTab` hiển thị hướng dẫn.<br>`_openConsultation` mở tư vấn. | `breath_care_result_screen.dart` |
| [cai_dat_ung_dung.dart](lib/ui/cai_dat_ung_dung.dart) | Điều chỉnh ngôn ngữ, cỡ chữ và tùy chọn thông báo.<br>`normalize` chuẩn hóa cỡ chữ.<br>`BreathCareNotificationSettingsScreen` cấu hình thông báo.<br>`LanguageSetting` chọn ngôn ngữ. | `breath_care_settings_screen.dart` |
| [man_hinh_dang_nhap.dart](lib/ui/man_hinh_dang_nhap.dart) | Đăng nhập bằng tài khoản đã tạo hoặc Google.<br>`_submit` nhận thông tin đăng nhập.<br>`_authenticate` thực hiện xác thực.<br>`_openRegistration` chuyển sang đăng ký. | `breath_care_sign_in_screen.dart` |
| [man_hinh_chao.dart](lib/ui/man_hinh_chao.dart) | Hiển thị màn hình khởi động, giới thiệu và lựa chọn đăng nhập.<br>`BreathCareSplashScreen` hiện màn khởi động.<br>`BreathCareOnboardingScreen` giới thiệu tính năng.<br>`BreathCareAuthWelcomeScreen` đưa ra lựa chọn truy cập. | `breath_care_welcome_screens.dart` |

<a id="widgets"></a>

## Thành phần dùng chung · `lib/ui/components/`

| Tệp hiện tại | Chức năng và cách tra mã | Tên cũ |
|---|---|---|
| [noi_dung_hien_thi_danh_gia.dart](lib/ui/components/noi_dung_hien_thi_danh_gia.dart) | Chuẩn bị nội dung đánh giá dùng chung cho giao diện.<br>`assessmentDisplayText` chuẩn bị văn bản hiển thị.<br>`assessmentOverview` tạo nội dung tổng quan. | `assessment_display_text.dart` |
| [dong_ho_chai_rang.dart](lib/ui/components/dong_ho_chai_rang.dart) | Hiển thị bộ đếm thời gian chải răng.<br>`_toggleStartPause` chạy hoặc tạm dừng.<br>`_selectDuration` chọn thời lượng.<br>`_currentPhaseLabel` hiển thị giai đoạn hiện tại. | `brushing_timer_dialog.dart` |
| [lop_huong_dan.dart](lib/ui/components/lop_huong_dan.dart) | Làm nổi bật từng nút và hiển thị hướng dẫn thao tác.<br>`GuidedTourStep` mô tả một bước.<br>`GuidedTourOverlay` hiển thị hướng dẫn.<br>`getClip` khoét vùng cần làm nổi bật. | `guided_tour_overlay.dart` |
| [hieu_ung_mo_man_hinh.dart](lib/ui/components/hieu_ung_mo_man_hinh.dart) | Tạo hiệu ứng khi nội dung mới xuất hiện.<br>`ScreenEntrance` áp dụng hiệu ứng khi hiện nội dung. | `screen_entrance.dart` |
| [lop_phu_phan_tich_luoi.dart](lib/ui/components/lop_phu_phan_tich_luoi.dart) | Vẽ lớp phân tích lên ảnh lưỡi.<br>`_restoreLayers` khôi phục lớp đang bật.<br>`_openSettings` chọn lớp.<br>`_photoRect` tính vùng ảnh.<br>`_TongueOverlayPainter` vẽ lớp phủ. | `tongue_analyzed_canvas_overlay.dart` |
| [trinh_xem_anh_luoi.dart](lib/ui/components/trinh_xem_anh_luoi.dart) | Xem ảnh, phóng to và điều chỉnh các lớp hiển thị.<br>`_open` mở ảnh.<br>`_details` xem chi tiết.<br>`_resetZoom` đặt lại tỷ lệ. | `tongue_image_viewer.dart` |
| [duong_vien_luoi.dart](lib/ui/components/duong_vien_luoi.dart) | Dựng đường bao lưỡi để vẽ trên ảnh.<br>`smoothTongueOutline` làm mượt đường bao trước khi vẽ. | `tongue_outline_path.dart` |

## Chủ đề · `lib/ui/theme/`

| Tệp hiện tại | Chức năng và cách tra mã | Tên cũ |
|---|---|---|
| [giao_dien_chung.dart](lib/ui/theme/giao_dien_chung.dart) | Quy định màu, kiểu chữ và chủ đề dùng chung.<br>`BreathCareColors` tập hợp màu.<br>`lightTheme` thiết lập giao diện sáng. | `breath_care_theme.dart` |

<a id="lang"></a>

## Ngôn ngữ · `lib/l10n/`

| Tệp hiện tại | Chức năng và cách tra mã | Tên cũ |
|---|---|---|
| [ngon_ngu.dart](lib/l10n/ngon_ngu.dart) | Chọn và chuyển ngôn ngữ giao diện, tra cứu bản dịch và thay tham số.<br>`resolveLanguage` chọn ngôn ngữ phù hợp, mặc định tiếng Việt khi không hỗ trợ.<br>`forLocale` nạp và lưu tạm bản dịch.<br>`translate` dịch chuỗi.<br>`_match` khớp mẫu có tham số. | `language.dart` |

<a id="data"></a>

## Nguồn dữ liệu và tài khoản · `lib/data/`

### Danh mục địa chỉ Việt Nam

Đăng ký và chỉnh sửa hồ sơ dùng [danh mục đóng gói sẵn](assets/dia_chi_viet_nam.json) ngay lần đầu mở ứng dụng, kể cả khi không có mạng. Danh mục 3 cấp cũ có 63 tỉnh, thành và được giữ nguyên. Danh mục 2 cấp có 34 tỉnh, thành.

Khi khởi động, [VietnamAddresses](lib/data/dia_chi_viet_nam.dart) kiểm tra bản phát hành mới của [nguồn dữ liệu](https://github.com/thanglequoc/vietnamese-provinces-database/releases) trong nền. Ứng dụng chỉ tải danh mục 2 cấp khi có phiên bản mới hơn. Nếu dữ liệu hợp lệ và số tỉnh, thành vẫn là 34, ứng dụng lưu bản cập nhật để dùng từ lần mở tiếp theo. Nếu mất mạng hoặc dữ liệu mới không hợp lệ, ứng dụng tiếp tục dùng bản đã lưu hoặc bản đi kèm.

Để kiểm tra cả kết nối tới nguồn thực, chạy `flutter test --dart-define=LIVE_ADDRESS_TEST=true test/tai_pack_dia_chi_test.dart`.

### Các tệp dữ liệu và tài khoản

| Tệp hiện tại | Chức năng và cách tra mã | Tên cũ |
|---|---|---|
| [dich_vu_thong_bao.dart](lib/data/dich_vu_thong_bao.dart) | Đồng bộ lời nhắc, ngôn ngữ, tùy chọn và trạng thái đã đọc với Android.<br>`selectAccount` chọn tài khoản.<br>`watch` theo dõi thay đổi.<br>`sync` đồng bộ lịch.<br>`markRead` đánh dấu đã đọc.<br>`setPreferences` lưu tùy chọn. | `care_notification_service.dart` |
| [dang_nhap_google.dart](lib/data/dang_nhap_google.dart) | Nhận thông tin tài khoản từ Google và xử lý lỗi đăng nhập.<br>`authenticate` thực hiện đăng nhập Google. | `google_account_provider.dart` |
| [kho_tai_khoan.dart](lib/data/kho_tai_khoan.dart) | Quản lý tài khoản cục bộ và khôi phục phiên đăng nhập.<br>`register` tạo tài khoản.<br>`restoreSession` phục hồi phiên.<br>`signIn` đăng nhập.<br>`signInWithGoogle` đăng nhập Google.<br>`completeProfileSetup` hoàn tất hồ sơ.<br>`signOut` đăng xuất. | `local_account_repository.dart` |
| [bo_nho_anh_tam.dart](lib/data/bo_nho_anh_tam.dart) | Dọn ảnh tạm khi thao tác chọn ảnh bị gián đoạn.<br>`readPickedPhoto` đọc ảnh.<br>`removePickedPhotoCopy` xóa bản sao.<br>`discardInterruptedPhotoSelection` dọn lựa chọn bị gián đoạn. | `picked_photo_cache.dart` |
| [doc_goi_cau_hoi.dart](lib/data/doc_goi_cau_hoi.dart) | Đọc và kiểm tra cấu trúc gói câu hỏi JSON.<br>`loadFromAssets` đọc tài nguyên.<br>`parse` chuyển JSON thành dữ liệu.<br>`validatePack` kiểm tra cấu trúc gói. | `question_pack_loader.dart` |
| [kho_cau_hoi.dart](lib/data/kho_cau_hoi.dart) | Cung cấp dữ liệu bảng hỏi theo định dạng gói JSON và dữ liệu dự phòng.<br>`loadQuestions` tải câu hỏi.<br>`defaultQuestions` cung cấp bộ mặc định.<br>`createSampleResult` tạo kết quả mẫu. | `questionnaire_repository.dart` |
| [trang_thai_huong_dan.dart](lib/data/trang_thai_huong_dan.dart) | Ghi nhớ người dùng đã xem hay bỏ qua hướng dẫn.<br>`shouldOffer` quyết định hiện hướng dẫn.<br>`markSeen` ghi nhận đã xem. | `user_guide_preferences.dart` |
| [bang_hoi_va_trong_so.dart](lib/data/bang_hoi_va_trong_so.dart) | Định nghĩa hai bộ câu hỏi, đáp án, điều kiện ẩn hiện và điểm từng nhóm.<br>`questions` định nghĩa câu đầu kỳ.<br>`followUpQuestions` định nghĩa câu theo dõi.<br>`visible` quyết định hiện câu.<br>`points` quy đổi đáp án thành điểm. | `weighted_questionnaire.dart` |

<a id="db"></a>

## Cơ sở dữ liệu và lịch chăm sóc · `lib/data/database/`

| Tệp hiện tại | Chức năng và cách tra mã | Tên cũ |
|---|---|---|
| [co_so_du_lieu.dart](lib/data/database/co_so_du_lieu.dart) | Mở SQLite và chuyển vùng dữ liệu theo tài khoản.<br>`selectAccount` chọn kho theo tài khoản.<br>`initialize` mở cơ sở dữ liệu.<br>`_runMigrations` nâng cấp lược đồ.<br>`exportClinicalBundleToFile` xuất dữ liệu.<br>`secureWipeAllData` xóa dữ liệu. | `breath_care_database.dart` |
| [luoc_do_du_lieu.dart](lib/data/database/luoc_do_du_lieu.dart) | Khai báo bảng, chỉ mục và các bước nâng cấp SQLite.<br>`databaseVersion` xác định phiên bản lược đồ dùng khi nâng cấp SQLite. | `breath_care_schema.dart` |
| [kho_lich_cham_soc.dart](lib/data/database/kho_lich_cham_soc.dart) | Đọc và lưu hồ sơ, lịch nhắc, hoạt động và lịch hẹn.<br>`upsertReminder` thêm hoặc cập nhật lời nhắc.<br>`saveAppointment` lưu lịch hẹn.<br>`logCareActivity` ghi hoạt động.<br>`calculateAdherenceSummary` tính mức tuân thủ.<br>`syncRemindersFromAssessment` cập nhật lịch theo kết quả. | `care_schedule_repository.dart` |
| [du_lieu_cham_soc.dart](lib/data/database/du_lieu_cham_soc.dart) | Định nghĩa hồ sơ, lời nhắc, nhật ký và thống kê chăm sóc.<br>`UserProfileRecord` lưu hồ sơ.<br>`CareReminder` mô tả lời nhắc.<br>`CareActivityLog` ghi hoạt động.<br>`CareAdherenceSummary` tổng hợp mức tuân thủ.<br>`AssessmentAnswerRecord` lưu đáp án. | `care_tracking_models.dart` |
| [ma_hoa_du_lieu_cuc_bo.dart](lib/data/database/ma_hoa_du_lieu_cuc_bo.dart) | Mã hóa và giải mã các trường dữ liệu lưu trên máy.<br>`openOrCreateInDirectory` mở hoặc tạo bộ mã hóa.<br>`encryptCompact` mã hóa dữ liệu.<br>`decryptCompactOrNull` giải mã.<br>`generatePseudonymCode` tạo mã thay thế danh tính. | `local_payload_cipher.dart` |

<a id="history"></a>

## Lịch sử và chu kỳ · `lib/data/history/`

| Tệp hiện tại | Chức năng và cách tra mã | Tên cũ |
|---|---|---|
| [du_lieu_lich_su.dart](lib/data/history/du_lieu_lich_su.dart) | Định nghĩa bản tóm tắt, ảnh, bộ lọc và chu kỳ đánh giá 15 ngày theo từng người.<br>`forPerson` xác định chu kỳ của từng người.<br>`matches` kiểm tra một lượt có thỏa bộ lọc. | `assessment_history_models.dart` |
| [kho_lich_su.dart](lib/data/history/kho_lich_su.dart) | Lưu và đọc kết quả, câu trả lời, ảnh và lớp phủ phân tích.<br>`cycleFor` tra chu kỳ.<br>`loadSummaries` tải tóm tắt.<br>`saveAssessmentAsync` lưu lượt.<br>`loadMedia` lấy ảnh.<br>`getAnswersForAssessment` đọc đáp án.<br>`calculateProgressTrend` tính xu hướng. | `assessment_history_repository.dart` |

## Kiểu dữ liệu nghiệp vụ · `lib/model/`

| Tệp hiện tại | Chức năng và cách tra mã | Tên cũ |
|---|---|---|
| [nguoi_duoc_danh_gia.dart](lib/model/nguoi_duoc_danh_gia.dart) | Nhận diện người được đánh giá để tách lịch sử từng người.<br>`key` nhận diện người được đánh giá.<br>`filterKey` phân biệt khi lọc.<br>`displayLabel` tạo nhãn hiển thị.<br>`FamilyMember` mô tả thành viên. | `assessment_person.dart` |
| [hien_thi_do_phu_reu.dart](lib/model/hien_thi_do_phu_reu.dart) | Định dạng tỷ lệ phủ rêu để hiển thị.<br>`percent` biểu diễn tỷ lệ phủ.<br>`color` chọn màu hiển thị. | `coating_coverage_display.dart` |
| [du_lieu_bang_hoi.dart](lib/model/du_lieu_bang_hoi.dart) | Định nghĩa câu hỏi, lựa chọn, quy tắc hợp lệ và cấu trúc kết quả đánh giá.<br>`validateSelection` kiểm tra lựa chọn.<br>`isComplete` kiểm tra đã trả lời đủ.<br>`TongueSegmentationModelOutput` chứa kết quả phân vùng.<br>`weightedTotal` trả tổng điểm.<br>`isFollowUp` phân biệt lượt theo dõi. | `questionnaire_models.dart` |
| [du_lieu_mau_reu_luoi.dart](lib/model/du_lieu_mau_reu_luoi.dart) | Biểu diễn màu rêu và nhãn hiển thị.<br>`displayLabel` trả nhãn hiển thị.<br>`storageValue` trả giá trị lưu trữ.<br>`fromJson` đọc dữ liệu đã lưu. | `tongue_coating_color.dart` |

<a id="score"></a>

## Đánh giá và tư vấn · `lib/engine/`

| Tệp hiện tại | Chức năng và cách tra mã | Tên cũ |
|---|---|---|
| [giao_dien_bo_phan_tich.dart](lib/engine/giao_dien_bo_phan_tich.dart) | Khai báo các bộ phân tích và nơi đăng ký bộ phân tích đang dùng.<br>`ITongueAnalyzer` quy định đầu vào và đầu ra phân tích.<br>`registerTongueAnalyzer` đăng ký bộ xử lý.<br>`ICausalDiagnosticEngine` định nghĩa giao diện suy luận. | `ai_interfaces.dart` |
| [tien_xu_ly_anh_dau_vao.dart](lib/engine/tien_xu_ly_anh_dau_vao.dart) | Chuẩn bị ảnh đầu vào cho mô hình phân tích.<br>`processRawPixels` xử lý điểm ảnh thô.<br>`applyColorNormalization` chuẩn hóa màu. | `clinical_image_preprocessor.dart` |
| [danh_gia_nhanh_chat_luong_anh.dart](lib/engine/danh_gia_nhanh_chat_luong_anh.dart) | Kiểm tra hướng, vị trí và độ đầy đủ của lưỡi trong khung.<br>`evaluatePixels` kiểm tra điểm ảnh.<br>`_calculateLaplacianVariance` ước lượng độ nét.<br>`toCameraQualityAssessment` chuyển kết quả sang trạng thái camera. | `lightweight_tongue_quality_model.dart` |
| [tinh_diem_va_tu_van.dart](lib/engine/tinh_diem_va_tu_van.dart) | Tổng hợp điểm, giải thích và chọn lời khuyên cho lần đầu hoặc lần theo dõi.<br>`evaluate` chọn nhánh đánh giá.<br>`initial` tính điểm đầu kỳ.<br>`followUp` so sánh lượt theo dõi.<br>`_result` tạo kết quả và lời khuyên. | `weighted_assessment.dart` |

<a id="vision"></a>

## Nhận diện và xử lý ảnh lưỡi · `lib/engine/vision/`

| Tệp hiện tại | Chức năng và cách tra mã | Tên cũ |
|---|---|---|
| [diem_goi_y_reu_luoi_litert.dart](lib/engine/vision/diem_goi_y_reu_luoi_litert.dart) | Tạo điểm gợi ý để phân vùng rêu lưỡi.<br>`fromCrop` tạo gợi ý từ ảnh cắt.<br>`select` chọn điểm cho bộ phân vùng. | `litert_coating_prompts.dart` |
| [phan_vung_litert_mobilesam.dart](lib/engine/vision/phan_vung_litert_mobilesam.dart) | Chạy chuỗi phân tích ảnh bằng LiteRT và MobileSAM.<br>`analyze` xử lý ảnh.<br>`_assessQuality` đánh giá chất lượng.<br>`analyzeCoating` phân tích rêu.<br>`_applyCoating` áp kết quả lên vùng lưỡi. | `litert_mobilesam_pipeline.dart` |
| [quet_luoi_truc_tiep.dart](lib/engine/vision/quet_luoi_truc_tiep.dart) | Xác định trạng thái khung hình và thời gian giữ ổn định trước khi tự chụp.<br>`decodeLiveTongueFrame` đọc khung hình.<br>`liveTongueBox` tìm hộp bao.<br>`liveTongueGuide` tạo hướng dẫn.<br>`livePhotoIssue` xác định lỗi.<br>`check` kiểm tra độ ổn định.<br>`confirmSurface` xác minh bề mặt. | `live_tongue_scan.dart` |
| [ghi_mat_na_png.dart](lib/engine/vision/ghi_mat_na_png.dart) | Chuyển mặt nạ phân vùng thành ảnh PNG.<br>`encode` ghi mặt nạ thành PNG.<br>`_crc32` tính mã kiểm tra khối dữ liệu. | `mask_png_writer.dart` |
| [kiem_tra_goi_mo_hinh.dart](lib/engine/vision/kiem_tra_goi_mo_hinh.dart) | Kiểm tra nguồn nhãn được phép dùng cho từng bước phân tích.<br>`accepts` kiểm tra bộ mô hình có đáp ứng chính sách nạp. | `model_bundle_policy.dart` |
| [chay_mo_hinh_onnx.dart](lib/engine/vision/chay_mo_hinh_onnx.dart) | Gửi tensor qua kênh Android, nạp mô hình và quản lý bộ chạy dự phòng.<br>`loadFromAsset` nạp mô hình.<br>`run` chạy suy luận.<br>`selectBundle` chọn bộ mô hình.<br>`detectLiveTongue` tìm lưỡi trực tiếp.<br>`confirmLiveTongue` xác minh.<br>`analyzeRgbImage` phân tích ảnh tĩnh. | `onnx_tensor_runner.dart` |
| [danh_gia_anh_sau_chup_onnx.dart](lib/engine/vision/danh_gia_anh_sau_chup_onnx.dart) | Kiểm tra ảnh sau chụp và tạo kết quả nhận diện để người dùng xác nhận.<br>`recognizePhoto` nhận diện ảnh.<br>`evaluateAnalysis` xét chất lượng.<br>`confirmCapture` xác nhận kết quả.<br>`buildSegmentationOutput` đóng gói dữ liệu phân vùng. | `onnx_tongue_post_capture_evaluator.dart` |
| [do_day_reu_theo_vung.dart](lib/engine/vision/do_day_reu_theo_vung.dart) | Đánh giá độ dày rêu trên từng vùng lưỡi đủ điều kiện.<br>`estimate` ước lượng độ dày.<br>`_crop` cắt từng vùng.<br>`_predict` dự đoán.<br>`_classify` phân lớp. | `regional_coating_thickness.dart` |
| [quy_trinh_phan_tich_luoi.dart](lib/engine/vision/quy_trinh_phan_tich_luoi.dart) | Phối hợp các bước nhận diện, kiểm tra và phân vùng lưỡi.<br>`localizeVerifiedTongue` xác định vị trí và kiểm tra lưỡi.<br>`analyze` điều phối phân tích.<br>`_segmentPhoto` phân vùng ảnh.<br>`analyzeCoating` xử lý rêu. | `three_model_tongue_pipeline.dart` |
| [dau_vao_mau_reu_luoi.dart](lib/engine/vision/dau_vao_mau_reu_luoi.dart) | Chuẩn bị dữ liệu ảnh cho bộ phân loại màu rêu.<br>`prepare` tạo đầu vào phân loại màu.<br>`_resize` đổi kích thước. | `tongue_coating_color_input.dart` |
| [phan_loai_mau_reu_luoi.dart](lib/engine/vision/phan_loai_mau_reu_luoi.dart) | Chạy mô hình phân loại màu rêu và đọc kết quả.<br>`estimate` dự đoán màu.<br>`decode` chuyển đầu ra mô hình thành nhãn. | `tongue_coating_color_model.dart` |
| [hinh_hoc_luoi.dart](lib/engine/vision/hinh_hoc_luoi.dart) | Tính tọa độ, mốc và các vùng trên lưỡi.<br>`fromPosteriorLine` xác định hình học theo đường phía sau.<br>`grid` dựng lưới.<br>`partition` chia vùng.<br>`clean` làm sạch mặt nạ. | `tongue_geometry.dart` |
| [hien_thi_mat_na_luoi.dart](lib/engine/vision/hien_thi_mat_na_luoi.dart) | Tạo lớp phủ trực quan từ mặt nạ lưỡi và rêu.<br>`estimatePortraitLandmarks` ước lượng mốc hướng.<br>`extractTongueContour` lấy đường bao.<br>`extractRegionDividers` lấy đường chia vùng.<br>`renderOverlayImage` dựng ảnh có lớp phủ. | `tongue_mask_visualizer.dart` |
| [bo_chuyen_doi_mo_hinh_luoi.dart](lib/engine/vision/bo_chuyen_doi_mo_hinh_luoi.dart) | Chuyển đổi giữa dữ liệu của mô hình và các kiểu dữ liệu phân tích.<br>`detect` tìm hộp bao.<br>`suppress` lọc hộp trùng.<br>`MobileNetV3AutoQuality` đánh giá chất lượng.<br>`segment` tạo mặt nạ. | `tongue_model_adapters.dart` |
| [xem_truoc_anh_luoi.dart](lib/engine/vision/xem_truoc_anh_luoi.dart) | Chuẩn bị ảnh xem trước khi xác nhận.<br>`sourcePoint` chuyển điểm trên ảnh xem trước về ảnh nguồn. | `tongue_photo_preview.dart` |
| [can_chinh_anh_luoi.dart](lib/engine/vision/can_chinh_anh_luoi.dart) | Căn ảnh và lớp phủ theo hướng dọc của lưỡi.<br>`fromHistory` dựng lại từ lịch sử.<br>`project` chuyển tọa độ sang ảnh đã chỉnh.<br>`inverse` đổi ngược tọa độ.<br>`render` dựng ảnh. | `tongue_portrait.dart` |
| [tien_xu_ly_anh_thi_giac.dart](lib/engine/vision/tien_xu_ly_anh_thi_giac.dart) | Chuyển kích thước và chuẩn hóa dữ liệu ảnh cho các bước thị giác.<br>`letterbox` đổi kích thước và thêm viền.<br>`crop` cắt ảnh.<br>`balanceExposure` cân bằng sáng.<br>`restoreLabels` đưa nhãn về tọa độ ảnh. | `vision_preprocessing.dart` |
| [kieu_du_lieu_thi_giac.dart](lib/engine/vision/kieu_du_lieu_thi_giac.dart) | Khai báo ảnh RGB, tensor, khung phát hiện, mặt nạ và kết quả phân vùng.<br>`RgbImage` biểu diễn ảnh.<br>`PixelBox` biểu diễn hộp bao.<br>`TensorData` chứa tensor.<br>`TongueMasks` chứa mặt nạ.<br>`TongueAnalysis` chứa kết quả phân tích. | `vision_types.dart` |

<a id="tests"></a>

## Kiểm thử tự động · `test/`

| Tệp hiện tại | Chức năng và cách tra mã | Tên cũ |
|---|---|---|
| [lich_su_theo_nguoi_test.dart](test/lich_su_theo_nguoi_test.dart) | Phân tách lịch sử và khôi phục ảnh theo người. | `assessment_history_identity_test.dart` |
| [quy_trinh_nghiep_vu_test.dart](test/quy_trinh_nghiep_vu_test.dart) | Kiểm tra luồng nghiệp vụ qua nhiều bước. | `breath_care_business_workflow_test.dart` |
| [co_so_du_lieu_sqlite_test.dart](test/co_so_du_lieu_sqlite_test.dart) | Kiểm tra lưu trữ trên SQLite. | `breath_care_sqlite_database_test.dart` |
| [thong_bao_cham_soc_test.dart](test/thong_bao_cham_soc_test.dart) | Kiểm tra đồng bộ lịch nhắc và hộp thông báo. | `care_notifications_test.dart` |
| [lop_phu_reu_luoi_test.dart](test/lop_phu_reu_luoi_test.dart) | Kiểm tra cách vẽ và bật tắt lớp phủ. | `coating_overlay_test.dart` |
| [thanh_dieu_huong_co_dinh_test.dart](test/thanh_dieu_huong_co_dinh_test.dart) | Kiểm tra thanh điều hướng cố định ở Trang chủ và Cá nhân. | `floating_navigation_test.dart` |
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

| Tệp hiện tại | Chức năng và cách tra mã | Tên cũ |
|---|---|---|
| [kiem_tra_mau_reu_android.dart](tool/kiem_tra_mau_reu_android.dart) | Đối chiếu kết quả màu rêu trên Android. | `check_coating_color_android.dart` |
| [kiem_tra_gioi_thieu_android.py](tool/kiem_tra_gioi_thieu_android.py) | Kiểm tra luồng giới thiệu trên máy ảo Android dùng riêng cho kiểm thử. | `verify_onboarding_android.py` |

## Cấu hình và tài nguyên

| Thành phần | Vai trò |
|---|---|
| [pubspec.yaml](pubspec.yaml) và [pubspec.lock](pubspec.lock) | Khai báo phiên bản, phụ thuộc, tài nguyên đóng gói và phiên bản thư viện đã giải quyết. |
| [analysis_options.yaml](analysis_options.yaml) | Quy tắc phân tích tĩnh Dart. |
| [assets/models](assets/models/) | Mô hình và cấu hình. Bắt đầu từ [cấu hình ONNX](assets/models/compact/tongue_pipeline.json) và [danh mục LiteRT](assets/models/litert/manifest.json). |
| [assets/images](assets/images/) | Biểu tượng, ảnh ví dụ và hình hướng dẫn. |
| [test/fixtures](test/fixtures/) | Dữ liệu đối chiếu dùng trong kiểm thử màu rêu. |
| [Android](android/app/src/main/kotlin/com/example/mobileapp/mobileapp/) | `MainActivity.kt` kết nối Flutter với Android. `LiteRtTongueRuntime.kt` chạy LiteRT. `TongueImageSaver.kt` lưu và chia sẻ ảnh. `CareReminderNotifications.kt` xử lý lịch nhắc. |
| [ios](ios/), [web](web/), [windows](windows/) | Khung dự án cho các nền tảng khác. Các chức năng có kênh Android cần được kiểm tra riêng khi chuyển nền tảng. |
| `model new/`, `tongue_train/`, `train_data/` | Mã, kết quả và dữ liệu huấn luyện trong bản làm việc cục bộ. Các thư mục này có thể vắng mặt trong bản chỉ chứa mã ứng dụng. |
| `docs/` | Tài liệu cục bộ theo từng phiên bản. Số câu trong tài liệu cũ có thể khác bảng hỏi hiện hành. |

<a id="native"></a>

## Phần Android

| Tệp | Khi nào cần đọc |
|---|---|
| [AndroidManifest.xml](android/app/src/main/AndroidManifest.xml) | Tra quyền, màn hình khởi chạy và thành phần nhận sự kiện Android. |
| [build.gradle.kts](android/app/build.gradle.kts) | Tra cấu hình SDK, thư viện native và cách ký APK. |
| [MainActivity.kt](android/app/src/main/kotlin/com/example/mobileapp/mobileapp/MainActivity.kt) | `configureFlutterEngine` đăng ký kênh gọi từ Flutter. `onNewIntent` nhận yêu cầu mới. `onActivityResult` xử lý kết quả trả về. `onDestroy` giải phóng tài nguyên. |
| [LiteRtTongueRuntime.kt](android/app/src/main/kotlin/com/example/mobileapp/mobileapp/LiteRtTongueRuntime.kt) | `assess` đánh giá chất lượng, `detect` nhận diện, `encode` tạo đặc trưng ảnh và `segmentCoating` phân vùng rêu. `close` đóng bộ chạy. |
| [TongueImageSaver.kt](android/app/src/main/kotlin/com/example/mobileapp/mobileapp/TongueImageSaver.kt) | `register` mở kênh xử lý ảnh. `save` lưu ảnh, `share` chia sẻ ảnh và `writeAsync` ghi dữ liệu bất đồng bộ. |
| [CareReminderNotifications.kt](android/app/src/main/kotlin/com/example/mobileapp/mobileapp/CareReminderNotifications.kt) | `sync` đồng bộ lời nhắc. `nextTime` tính lần nhắc kế tiếp, `schedule` đặt lịch, `reschedule` đặt lại và `deliver` hiển thị thông báo. `markRead` đánh dấu đã đọc. |
| [CareReminderScheduleTest.kt](android/app/src/test/kotlin/com/example/mobileapp/mobileapp/CareReminderScheduleTest.kt) | Kiểm tra ngày trong tuần, khoảng lặp, lịch hằng ngày, lịch hẹn và trường hợp tắt nhắc. |

<a id="models"></a>

## Mô hình đóng gói cùng ứng dụng

[pubspec.yaml](pubspec.yaml) đóng gói 8 tệp mô hình với tổng dung lượng **29.737.442 byte** trước nén (1 MB = 1.000.000 byte). [Cấu hình ONNX](assets/models/compact/tongue_pipeline.json), [danh mục LiteRT](assets/models/litert/manifest.json) và [hàm chọn bộ mô hình](lib/engine/vision/chay_mo_hinh_onnx.dart) cho biết ứng dụng nạp tệp nào. Một lượt xử lý có thể chỉ dùng một phần các tệp dưới đây.

ONNX lưu trọng số YOLO11n ở dạng INT8 và trọng số của hai U-Net cùng MobileNetV3 ở dạng FP16. Các phép tính vẫn dùng FP32. Các tệp LiteRT giữ nguyên. Các tệp trong `research/` không được đóng gói vào ứng dụng. Ứng dụng ngừng chạy hai ước tính màu, vẫn đọc được lịch sử cũ và tính độ phủ theo 6 vùng.

| Thư mục trong `assets/models/` | Tên tệp | Chức năng |
|---|---|---|
| `compact/` | `yolo11n_tongue_detector_v4.onnx` | Tìm hộp bao lưỡi. `v4` là phiên bản tinh chỉnh của dự án. Kiến trúc là YOLO11n. |
| `compact/` | `mobile_unet_capture_v4.onnx` | Xác minh vùng lưỡi khi chụp. |
| `compact/` | `mobilenet_iqa_auto.onnx` | Ước lượng chất lượng ảnh. |
| `compact/` | `mobile_unet.onnx` | Phân vùng trong luồng ONNX. |
| `litert/models/` | `iqa.tflite` | Đánh giá chất lượng ảnh với LiteRT. |
| `litert/models/` | `tongue.tflite` | Nhận diện lưỡi trong bộ LiteRT. |
| `litert/models/` | `encoder.tflite` | Mã hóa ảnh thành đặc trưng cho MobileSAM. |
| `litert/models/` | `decoder.tflite` | Tạo mặt nạ từ đặc trưng ảnh và điểm gợi ý. |

<a id="train"></a>

## Huấn luyện và đánh giá tại máy

[BreathCare_Training.ipynb](model%20new/notebooks/BreathCare_Training.ipynb) gộp 13 phần trong một notebook. Chọn số phần bằng `SELECTED`. Mặc định `RUN_TRAINING = False` để xem trước. Cần có các script, dữ liệu và checkpoint tương ứng trên máy.

Bảng dưới liệt kê script cục bộ. Cột Notebook chỉ số phần trong tệp hợp nhất. Các tệp sau phục vụ nhiều thử nghiệm. Để xác định mô hình thực sự có trong ứng dụng, đối chiếu với bảng đóng gói ở trên.

**Đọc kết quả detector v4** trong `training/detector_v4/KET_QUA.md`. Khi so sánh độ trễ, `benchmark_detector_latency.py` chỉ đo thời gian suy luận CPU sau khi làm nóng. Thời gian kiểm tra độ ổn định, lấy ảnh từ camera, kiểm tra sau chụp và hiển thị kết quả đều nằm ngoài phép đo đó.


### Nhận diện và kiểm tra ảnh

| Tệp | Chức năng | Notebook |
|---|---|---|
| `train_tongue_detector.py` | Tinh chỉnh YOLO với các ảnh lưỡi lệch tâm. | `notebooks/07_train_tongue_detector.ipynb` |
| `finetune_detector_v4.py` | Tinh chỉnh ba lớp tích chập phân loại của YOLO11n. | 13 |
| `verify_detector_v4.py` | Đối chiếu hộp phát hiện chưa chắc chắn với mặt nạ toàn lưỡi qua `overlap`. | — |
| `benchmark_detector_latency.py` | Chạy xen kẽ hai bản YOLO trên cùng đầu vào và tổng hợp thời gian bằng `describe`. | — |
| `train_tongue_surface.py` | Kiểm tra nhãn đa giác và chuẩn bị huấn luyện mặt nạ cùng hộp bao. | `notebooks/05_train_tongue_surface.ipynb` |
| `train_tongue_localization.py` | Tinh chỉnh Mobile U-Net toàn lưỡi và đo kết quả bản ONNX. | `notebooks/06_train_tongue_localization.ipynb` |
| `compare_tongue_localization.py` | So sánh các bản định vị trên cùng tập người và xếp hạng theo điều kiện kiểm định. | — |
| `evaluate_tongue_surface.py` | Đo độ chồng khớp mặt nạ và mức bao phủ chiều dài lưỡi. | — |
| `fine_tune_tongue_capture.py` | Tinh chỉnh mô hình chụp và dùng `choose_models` chọn trên tập validation. | `notebooks/08_fine_tune_tongue_capture.ipynb` |
| `test_capture_finetune.py` | Kiểm tra quy tắc chọn mô hình khi kết quả validation giảm. | — |
| `review_tongue_capture.py` | Dựng ảnh ví dụ nhận đúng và sai để xem lại. | — |
| `release_tongue_capture.py` | Xác minh mô hình đã chọn bằng `verify_model` và lập báo cáo bằng `make_report`. | — |
| `train_surface_v5.py` | Chuẩn bị dữ liệu và huấn luyện phân vùng toàn lưỡi phiên bản v5. | `notebooks/09_train_surface_v5.ipynb` |
| `evaluate_surface_v5.py` | Xuất mô hình đã chọn và đánh giá trên độ phân giải gốc. | — |
| `tune_capture_large.py` | Huấn luyện tiếp từ checkpoint Large và kiểm tra kết quả. | `notebooks/10_tune_capture_large.ipynb` |
| `train_presence_v2.py` | Tinh chỉnh riêng đầu ra `no_tongue` để nhận biết ảnh thiếu lưỡi. | `notebooks/11_train_presence_v2.ipynb` |
| `check_capture_v5.py` | Thử các biến thể ảnh khó, nhóm kết quả theo ảnh gốc. | — |

### Thuộc tính, màu và độ dày rêu

| Tệp | Chức năng | Notebook |
|---|---|---|
| `train_tongue_attributes.py` | Huấn luyện bộ phân loại bốn nhóm thuộc tính và xuất ONNX. | `notebooks/01_train_tongue_attributes.ipynb` |
| `finalize_tongue_attributes.py` | Đánh giá và xuất checkpoint tốt nhất sau khi dừng huấn luyện. | — |
| `infer_tongue_attributes.py` | Chạy mô hình thuộc tính trên một ảnh. | — |
| `prepare_coating_color.py` | Kiểm tra nhãn màu và loại ảnh trùng đã xác minh giữa các tập. | `notebooks/03_prepare_coating_color.ipynb` |
| `train_tongue_coating_color.py` | Huấn luyện phân loại màu đa nhãn và hiệu chỉnh ngưỡng qua `calibrate`. | `notebooks/04_train_tongue_coating_color.ipynb` |
| `infer_tongue_coating_color.py` | Chuẩn bị ảnh đã tách lưỡi và phân loại màu. | — |
| `generate_coating_color_input_fixture.py` | Tạo giá trị tham chiếu bằng Pillow để kiểm tra tiền xử lý ảnh trong Flutter. | — |
| `test_coating_color.py` | Kiểm tra nhãn, phát hiện trùng và các trường hợp biên khi suy luận. | — |
| `train_tongue_coating_thickness.py` | Huấn luyện bộ phân loại rêu dày hoặc mỏng. | `notebooks/02_train_tongue_coating_thickness.ipynb` |
| `continue_coating.py` | Huấn luyện tiếp các mô hình rêu trên cách chia dữ liệu đã kiểm tra. | `notebooks/12_continue_coating.ipynb` |

### Kiểm tra, lượng tử hóa và đóng gói

| Tệp | Chức năng | Notebook |
|---|---|---|
| `smoke_test.py` | Kiểm tra kích thước, mã SHA-256 và chạy thử mô hình LiteRT. | — |
| `package_int8.py` | Lượng tử hóa trọng số ONNX. Đầu vào và phép tính vẫn dùng FP32. Kiểm tra đường dẫn `stage` đang trỏ tới `outputs/android_int8_55` trước khi chạy. | — |
| `validate_int8.py` | So sánh dự đoán trước và sau lượng tử hóa trên CPU với dữ liệu để riêng. | — |
| `package_tongue_surface.py` | Đóng gói mô hình bề mặt và hộp bao. | — |
| `package_tongue_attributes.py` | Gom mô hình thuộc tính, chỉ số và mã nguồn. | — |
| `package_tongue_coating_color.py` | Tạo gói mô hình màu, báo cáo, biểu đồ và ví dụ. | — |
| `package_tongue_coating_thickness.py` | Xuất mô hình độ dày sang ONNX và đóng gói. | — |
| `summarize_continuation.py` | Tổng hợp các chỉ số sau khi đánh giá những lượt huấn luyện tiếp. | — |
| `package_continuation.py` | Gom mô hình ứng viên, chỉ số và mã chạy, loại ảnh tập dữ liệu khỏi gói. | — |
| `watch_tongue_epoch_limit.ps1` | Theo dõi tiến trình huấn luyện theo mã tiến trình và giới hạn số epoch. | — |

<a id="build"></a>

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
