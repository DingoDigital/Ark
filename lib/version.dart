/// Which Ark this is. The rules, and what to do before raising the middle
/// number: docs/SYNC.md, "Versions".
const appVersion = '0.13.2';

/// How Ark keeps and sends things: the middle number of [appVersion]. Every
/// Ark reads what's kept under this number or a lower one, and leaves alone
/// what's kept under a higher one.
const arkFormat = 13;

/// The last one from before Ark wrote the number down: without one, it's this.
const firstFormat = 13;

/// The middle number in a name such as "Ark 0.14.2 (build 40)".
int? formatIn(String name) => int.tryParse(RegExp(r'\b\d+\.(\d+)\.\d+').firstMatch(name)?[1] ?? '');
