import '../../model/du_lieu_bang_hoi.dart';

// Chỉ đổi cách diễn đạt khi hiển thị, giữ nguyên nội dung đã lưu.
String assessmentDisplayText(String text) {
  const replacements = {
    'Ưu tiên kiểm tra tổn thương niêm mạc trực tiếp, kể cả khi điểm ảnh thấp.':
        'Ưu tiên kiểm tra trực tiếp tổn thương niêm mạc.',
    'Bạn cảm thấy mùi đã giảm rõ rệt và điểm rêu lưỡi dưới ngưỡng lưu ý.': 'Bạn cảm thấy mùi đã giảm rõ rệt và ảnh cho thấy mức rêu lưỡi dưới ngưỡng lưu ý.',
    'Xem mục Việc nên làm để biết nơi có thể tìm hỗ trợ.':
        'Xem phần gợi ý để biết nơi có thể tìm hỗ trợ.',
    'Xem danh sách bên dưới và mục Việc nên làm để biết cách theo dõi tiếp.':
        'Xem phần gợi ý để biết cách theo dõi tiếp.',

    'Rêu vi khuẩn cuống lưỡi (WTCI)': 'Rêu ở gốc lưỡi',
    'Rêu tập trung tại 1/3 sau cuống lưỡi sản sinh hợp chất lưu huỳnh dễ bay hơi (VSC).':
        'Ảnh cho thấy nhiều rêu ở phần sau của lưỡi.',
    'Viêm nướu & Mảng bám nha chu': 'Dấu hiệu ở răng và nướu',
    'Tình trạng sưng đỏ, chảy máu nướu hoặc cao răng tích tụ tạo ổ vi khuẩn kỵ khí.': 'Bạn đã báo có dấu hiệu ở răng hoặc nướu, chẳng hạn chảy máu nướu hoặc có cao răng.',
    'Trào ngược & Giảm tiết nước bọt': 'Dấu hiệu trào ngược',
    'Khô rát khoang miệng': 'Khô miệng',
    'Môi trường thiếu nước bọt tạo điều kiện cho vi khuẩn kỵ khí phân hủy protein.':
        'Các câu trả lời về trào ngược hoặc khô miệng là thông tin đáng lưu ý.',
    'Dịch tiết đường hô hấp trên': 'Dấu hiệu ở mũi hoặc họng',
    'Chảy dịch sau mũi và ứ đọng vi khuẩn tại hốc amidan.':
        'Bạn đã báo có dấu hiệu liên quan đến mũi hoặc họng.',
    'Sinh lý khoang miệng bình thường': 'Chưa thấy yếu tố rõ ràng',
    'Không ghi nhận ổ tích tụ vi khuẩn bất thường.':
        'Ảnh và câu trả lời chưa cho thấy nhiều điểm cần chú ý.',
    'Cuống lưỡi': 'Gốc lưỡi',
    'Thân/Đầu lưỡi': 'Thân và đầu lưỡi',
    'chỉ số phủ rêu WTCI 6 vùng': 'mức rêu lưỡi',
    'Chụp lại ảnh lưỡi để đối chiếu độ phủ rêu WTCI 6 vùng và đo mức độ cải thiện trên biểu đồ lịch sử.':
        'Chụp ảnh lưỡi và trả lời lại bảng hỏi để so sánh với kết quả trước.',
    'AI đề xuất tăng thời gian chải răng lên ':
        'Dành thời gian chải răng khoảng ',
    ' theo quy tắc an toàn lâm sàng': '',
    'Kết quả đánh giá khách quan ở mức bình thường (nghi ngờ giả hôi miệng sinh lý). Bạn không cần điều trị xâm lấn; hãy yên tâm duy trì vệ sinh chuẩn và trao đổi bác sĩ nếu lo âu kéo dài.': 'Nếu bạn vẫn lo về mùi hơi thở, hãy trao đổi với nha sĩ để được kiểm tra.',
    'Giảm hoặc ngừng thuốc lá, rượu bia — đây là tác nhân làm khô niêm mạc miệng và tăng nhanh nồng độ khí VSC.': 'Giảm thuốc lá và rượu bia để hạn chế khô miệng và mùi hơi thở khó chịu.',
  };
  for (final entry in replacements.entries) {
    text = text.replaceAll(entry.key, entry.value);
  }
  return text;
}

String assessmentOverview(FullAssessmentResult result) {
  if (result.usesWeightedQuestionnaire) return result.aiExplanation;
  if (result.hasRedFlag) {
    return 'Một số câu trả lời của bạn cho thấy bạn cần được bác sĩ kiểm tra ngay. Xem mục Việc nên làm để biết nơi có thể tìm hỗ trợ.';
  }
  if (result.isPseudoHalitosis) {
    return 'Ảnh và câu trả lời chưa cho thấy nhiều yếu tố liên quan. Nếu bạn vẫn lo về mùi hơi thở, hãy trao đổi với nha sĩ.';
  }
  if (result.severityLevel == 0) {
    return 'Ảnh và câu trả lời của bạn chưa cho thấy nhiều điểm cần chú ý. Bạn có thể tiếp tục theo dõi qua các lần đánh giá.';
  }
  return 'Kết quả gợi ý một số yếu tố cần chú ý. Xem danh sách bên dưới và mục Việc nên làm để biết cách theo dõi tiếp.';
}
