import '../model/questionnaire_models.dart';

/// Baseline questionnaire from the two diagrams in Bảng hỏi app hôi miệng.docx.
/// The diagrams specify totals for Q3–Q6 and Q7–Q8, so each group is split evenly.
class WeightedQuestionnaire {
  WeightedQuestionnaire._();

  static final List<Question> questions = List.unmodifiable([
    _binary(
      1,
      'Bạn có thường xuyên ợ chua hoặc trào ngược không?',
      QuestionSection.systemic,
      3,
      'GERD',
    ),
    _binary(
      2,
      'Bạn có vấn đề kéo dài ở mũi, xoang hoặc amidan không?',
      QuestionSection.systemic,
      6.5,
      'SINUS',
    ),
    _binary(
      3,
      'Bạn có bệnh nền đang được theo dõi hoặc điều trị không?',
      QuestionSection.systemic,
      2.625,
      'CHRONIC_CONDITION',
    ),
    _binary(
      4,
      'Bạn có đang dùng thuốc khiến miệng khô hơn không?',
      QuestionSection.systemic,
      2.625,
      'MEDICATION_DRY_MOUTH',
    ),
    _binary(
      5,
      'Bạn có thường hút thuốc, uống rượu bia hoặc dùng đồ ăn nặng mùi không?',
      QuestionSection.hygiene,
      2.625,
      'ODOR_HABITS',
    ),
    _binary(
      6,
      'Bạn có chải răng ít hơn hai lần mỗi ngày không?',
      QuestionSection.hygiene,
      2.625,
      'LOW_BRUSH',
    ),
    _binary(
      7,
      'Bạn có thường bỏ qua việc làm sạch kẽ răng không?',
      QuestionSection.hygiene,
      3.5,
      'NO_EXTRA_TOOLS',
    ),
    _binary(
      8,
      'Bạn có thấy nướu dễ chảy máu khi chải răng không?',
      QuestionSection.oralSigns,
      3.5,
      'GINGIVITIS',
    ),
    _binary(
      9,
      'Bạn có đang đeo răng giả, khí cụ chỉnh nha hoặc mắc cài không?',
      QuestionSection.oralSigns,
      0,
      'DENTAL_APPLIANCE',
    ),
    _binary(
      10,
      'Bạn có thường thấy miệng khô hoặc dính không?',
      QuestionSection.oralSigns,
      0,
      'XEROSTOMIA',
    ),
    _binary(
      11,
      'Bạn có thường bỏ qua việc làm sạch mặt lưỡi không?',
      QuestionSection.hygiene,
      10,
      'NO_TONGUE_CLEAN',
    ),
    const Question(
      id: 'BC_Q12',
      cauhoi: 'Bạn nhận thấy mùi hơi thở từ khi nào?',
      nhom: QuestionSection.odor,
      trongso: 0,
      luachon: [
        AnswerOption(id: 'recent', noidung: 'Trong vài tuần gần đây'),
        AnswerOption(
          id: 'persistent',
          noidung: 'Đã kéo dài nhiều tuần hoặc lâu hơn',
        ),
        AnswerOption(id: 'unknown', noidung: 'Chưa nhận thấy hoặc không rõ'),
      ],
    ),
    _binary(
      13,
      'Mùi hơi thở có chủ yếu xuất hiện lúc mới ngủ dậy không?',
      QuestionSection.odor,
      0,
      'MORNING_ODOR',
    ),
    _binary(
      14,
      'Mùi có chủ yếu xuất hiện sau khi nhịn ăn hoặc ăn uống đồ nặng mùi không?',
      QuestionSection.odor,
      0,
      'TEMPORARY_ODOR',
    ),
    _binary(
      15,
      'Bạn có đau răng, răng lung lay, sưng nướu hoặc lỗ sâu răng không?',
      QuestionSection.oralSigns,
      28,
      'PERIODONTITIS',
    ),
    _binary(
      16,
      'Bạn có lo về mùi hơi thở dù người khác chưa xác nhận có mùi không?',
      QuestionSection.odor,
      0,
      'ODOR_CONCERN',
    ),
    _binary(
      17,
      'Trong gia đình có người mắc bệnh nha chu sớm hoặc có tiền sử mùi cơ thể giống mùi cá kéo dài không?',
      QuestionSection.systemic,
      0,
      'FAMILY_HISTORY',
    ),
  ]);

  static const oralQuestions = {7, 8, 11, 15};

  static Question _binary(
    int number,
    String prompt,
    QuestionSection section,
    double weight,
    String tag,
  ) => Question(
    id: 'BC_Q$number',
    cauhoi: prompt,
    nhom: section,
    trongso: weight,
    luachon: [
      AnswerOption(id: 'yes', noidung: 'Có', trongso: 1, clinicalTag: tag),
      AnswerOption(
        id: 'no',
        noidung: 'Không',
        clinicalTag: number == 11 ? 'TONGUE_CLEAN' : '',
      ),
    ],
  );
}
