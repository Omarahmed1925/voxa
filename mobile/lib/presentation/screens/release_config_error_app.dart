import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/config/app_config.dart';
import 'package:voxa/core/theme/app_spacing.dart';

/// Shown instead of the app when a release build was made without its HTTPS
/// backend URL (`releaseUrlProblem`). It never reaches users of a correct
/// build: it makes a wrong store build fail at the first launch, not quietly.
class ReleaseConfigErrorApp extends StatelessWidget {
  const ReleaseConfigErrorApp({super.key, required this.problem});

  static const String title = 'This build is misconfigured';

  final String problem;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(problem),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
