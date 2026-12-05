import 'package:app/core/platform/external_link_opener.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('opens only https pages', () async {
    const opener = UrlLauncherLinkOpener();

    expect(await opener.open(Uri.parse('http://digilocker.test/x')), isFalse);
    expect(await opener.open(Uri.parse('intent://digilocker.test')), isFalse);
    expect(await opener.open(Uri.parse('https:///no-host')), isFalse);
  });
}
