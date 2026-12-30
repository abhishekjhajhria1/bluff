/// Things players throw at each other. Purely for fun: they never touch the
/// rules. Tomatoes are free, the rest cost the thrower a few coins each.
enum Throwable {
  tomato('Tomato', 0),
  egg('Egg', 3),
  rose('Rose', 3, nice: true),
  duck('Rubber duck', 4),
  slipper('Slipper', 5),
  balloon('Water balloon', 5),
  crown('Paper crown', 5, nice: true),
  pie('Cream pie', 6),
  trout('Wet fish', 7),
  cake('Cake', 8),
  cactus('Cactus', 8),
  clock('Soft clock', 10),
  cloud('Rain cloud', 10),
  hive('Beehive', 12),
  anvil('Anvil', 15),
  goldTomato('Golden tomato', 0, premium: true);

  const Throwable(
    this.title,
    this.price, {
    this.premium = false,
    this.nice = false,
  });
  final String title;
  final int price;
  final bool premium;

  /// Thrown with love.
  final bool nice;
}

/// Things players can make their own animal do, whenever they like. Real tells
/// and fake ones look just the same.
enum Emote {
  laugh('Laugh'),
  sweat('Sweat'),
  wave('Wave'),
  dance('Dance'),
  cry('Cry'),
  rage('Rage'),
  yawn('Yawn'),
  kiss('Kiss');

  const Emote(this.title);
  final String title;
}
