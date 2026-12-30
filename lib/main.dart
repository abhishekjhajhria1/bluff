import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'client/bluff.dart';
import 'player/profile.dart';
import 'stage/stage.dart';
import 'ui/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Splash());
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final (profile, stage) = await (Profile.load(), Stage.create()).wait;
  final bluff = Bluff(profile: profile, stage: stage);
  await stage?.settled;
  runApp(BluffApp(bluff));
  await bluff.start();
}
