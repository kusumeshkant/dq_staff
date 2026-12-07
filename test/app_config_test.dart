import 'package:dq_staff/src/constants/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Run without --dart-define: the default flavor is prod and the production
  // backend must be selected. (A GRAPHQL_ENDPOINT override is ignored for prod.)
  test('default build is prod and targets the production backend', () {
    expect(AppConfig.isProd, isTrue);
    expect(AppConfig.graphqlEndpoint, 'https://api.dqstore.in/graphql');
  });

  test('no build points at a retired backend (Vercel, Azure)', () {
    for (final url in [AppConfig.prodGraphqlEndpoint, AppConfig.uatGraphqlEndpoint, AppConfig.graphqlEndpoint]) {
      expect(url, isNot(contains('vercel.app')));
      expect(url, isNot(contains('azurecontainerapps')));
    }
  });
}
