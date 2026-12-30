import 'dart:io';

/// This phone's IPv4 addresses on Wi-Fi, hotspot or Ethernet, best first.
/// Mobile data and VPN addresses are left out: nobody nearby can reach them.
Future<List<String>> lanAddresses() async {
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  );
  final found = [
    for (final i in interfaces)
      for (final a in i.addresses)
        if (isLanAddress(i.name, a.address)) (name: i.name, address: a.address),
  ];
  int score(({String name, String address}) i) =>
      RegExp('^(wlan|en|ap|swlan|bridge)').hasMatch(i.name) ? 0 : 1;
  found.sort((a, b) => score(a) - score(b));
  return [for (final f in found) f.address];
}

final _notLan = RegExp(
  r'^(rmnet|pdp_ip|ccmni|tun|tap|ppp|ipsec|utun|wg|docker|veth|br-|virbr|v4-|clat|lo)',
);

bool isLanAddress(String interface, String address) {
  if (_notLan.hasMatch(interface)) return false;
  final parts = address.split('.').map(int.tryParse).toList();
  if (parts.length != 4 || parts.contains(null)) return false;
  final a = parts[0]!, b = parts[1]!;
  return a == 10 || a == 192 && b == 168 || a == 172 && b >= 16 && b < 32;
}
