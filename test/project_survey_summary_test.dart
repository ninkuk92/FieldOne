import 'package:flutter_test/flutter_test.dart';
import 'package:field_report_mvp/project_survey_summary.dart';

void main() {
  test('counts survey groups rather than repair rows', () {
    expect(countStoredSurveyGroups('{"items":[{"id":"a","surveyNo":"1"},{"id":"b","surveyNo":"1"},{"id":"c","surveyNo":"2"},{"id":"d"}]}'), 3);
    expect(countStoredSurveyGroups(null), 0);
  });
  test('does not present malformed data as zero', () {
    expect(countStoredSurveyGroups('{broken'), isNull);
    expect(countStoredSurveyGroups('{"items":[{}]}'), isNull);
  });
}
