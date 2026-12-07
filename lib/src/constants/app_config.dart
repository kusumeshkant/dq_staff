class AppConfig {
  AppConfig._();

  // Set at build time via --dart-define=APP_FLAVOR=dev|uat|prod
  // Defaults to prod so accidental builds without --dart-define are always safe.
  static const _flavor = String.fromEnvironment('APP_FLAVOR', defaultValue: 'prod');

  static const String flavor  = _flavor;
  static const bool   isDev   = _flavor == 'dev';
  static const bool   isUat   = _flavor == 'uat';
  static const bool   isProd  = _flavor == 'prod';

  // Backend: one runtime on Render (WP-01).
  //   prod     → api.dqstore.in (Render dq-backend-prod, dq_production)
  //   uat, dev → Render dq-backend-uat (dq_uat). Dev never talks to production.
  static const String prodGraphqlEndpoint = 'https://api.dqstore.in/graphql';
  static const String uatGraphqlEndpoint  = 'https://dq-backend-uat.onrender.com/graphql';

  // Local testing only: --dart-define=GRAPHQL_ENDPOINT=http://localhost:4000/graphql
  // points a dev/uat build at a local backend. Ignored for prod builds.
  static const _endpointOverride = String.fromEnvironment('GRAPHQL_ENDPOINT');

  static const String _defaultGraphqlEndpoint =
      _flavor == 'prod' ? prodGraphqlEndpoint : uatGraphqlEndpoint;

  static const String graphqlEndpoint =
      (_endpointOverride != '' && _flavor != 'prod') ? _endpointOverride : _defaultGraphqlEndpoint;
}
