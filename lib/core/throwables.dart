/// Things players throw at each other. Purely for fun: they never touch the
/// rules. Tomatoes are free, the rest cost the thrower a few coins each.
enum Throwable {
  tomato('Tomato', 0),
  egg('Egg', 3),
  slipper('Slipper', 5),
  balloon('Water balloon', 5),
  cake('Cake', 8),
  rose('Rose', 3),
  goldTomato('Golden tomato', 0, premium: true);

  const Throwable(this.title, this.price, {this.premium = false});
  final String title;
  final int price;
  final bool premium;
}
