import 'feature_switch.dart';

/// Whether this landscape offers friend quests: the Friends tab as quest
/// home, quest cards on Today, quest links and the invite carried through an
/// install. Quest links wait until the answer is [known].
class QuestsFeature extends FeatureSwitch {
  QuestsFeature({super.directory}) : super('quests');

  static final instance = QuestsFeature();
}
