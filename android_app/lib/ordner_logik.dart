import 'angaben.dart';
import 'card_model.dart';
import 'collection_view.dart';

/// Karten in mehreren Ordnern (seit v0.24).
///
/// Eine Karte steht in einer Liste von Ordnern; der erste ist ihr eigentlicher. In der Sammlung
/// bleibt sie **ein** Eintrag und zaehlt deshalb ueberall nur einmal. Hier steht, wie sich diese
/// Liste beim Kopieren, Verschieben und Herausnehmen aendert - ohne Oberflaeche, damit es sich
/// pruefen laesst.

/// Steht danach zusaetzlich in [ziel].
List<String> ordnerDazu(List<String> ordner, String ziel) => ordner.contains(ziel) ? ordner : [...ordner, ziel];

/// Zieht von [von] nach [nach] um, die uebrigen Ordner bleiben. Ohne [von] liegt die Karte danach
/// nur noch in [nach].
List<String> ordnerUmgehaengt(List<String> ordner, {String? von, required String nach}) => von == null
    ? [nach]
    : {for (final o in ordner) o == von ? nach : o}.toList();

/// Ohne die Ordner in [weg]. Leer, wenn die Karte sonst nirgends steht.
List<String> ordnerOhne(List<String> ordner, Set<String> weg) => [for (final o in ordner) if (!weg.contains(o)) o];

/// Dieselben Ordner, [id] vorn.
List<String> ordnerZuerst(List<String> ordner, String id) => [id, for (final o in ordner) if (o != id) o];

bool gleicheOrdner(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Verlaesst die Karte beim Entfernen nur [ordnerId] und bleibt in einem anderen? Ohne Ordner
/// ("Alle Ordner") geht sie immer ganz.
bool bleibtAnderswo(CollectionEntry e, String? ordnerId) =>
    ordnerId != null && e.auchIn.isNotEmpty && e.liegtIn(ordnerId);

/// Gibt den [eintraege]n in der [sammlung] neue Ordner. Alles andere an ihnen bleibt, auch der
/// Platz. Zurueck kommt zu jedem geaenderten Eintrag, wo er vorher stand - fuer "Rückgängig".
Map<CollectionEntry, List<String>> ordnerAendern(
  List<CollectionEntry> sammlung,
  Iterable<CollectionEntry> eintraege,
  List<String> Function(CollectionEntry e) neu,
) {
  final menge = Set<CollectionEntry>.identity()..addAll(eintraege);
  final herkunft = Map<CollectionEntry, List<String>>.identity();
  for (final (i, e) in sammlung.indexed) {
    if (!menge.contains(e)) continue;
    final ordner = neu(e);
    if (ordner.isEmpty || gleicheOrdner(ordner, e.ordner)) continue;
    herkunft[sammlung[i] = e.mit(ordner: ordner)] = e.ordner;
  }
  return herkunft;
}

/// "Ersetzen" beim Einlesen: leert die [ziele] fuer den Inhalt der [zeilen]. Zurueck kommt, was
/// von der Sammlung bleibt, und wie oft jede Zeile noch aufzunehmen ist.
///
/// Was auch in einem anderen Ordner steht, bleibt dort. Nennt die Datei so eine Karte, ist es
/// dieselbe: Sie behaelt ihre Ordner und bekommt die Angaben der Zeile. Als neue Karte
/// aufgenommen, zaehlte sie doppelt.
({List<CollectionEntry> bestand, List<int> mengen}) ordnerErsetzen(
  List<CollectionEntry> sammlung,
  Set<String> ziele,
  List<({OpCard card, String folder, int anzahl, Angaben angaben})> zeilen,
) {
  final mengen = [for (final z in zeilen) z.anzahl];
  final stellen = <(String, String), List<int>>{};
  for (final (i, z) in zeilen.indexed) {
    stellen.putIfAbsent((z.card.id, z.folder), () => []).add(i);
  }
  final bestand = <CollectionEntry>[];
  for (final e in sammlung) {
    final ordner = ordnerOhne(e.ordner, ziele);
    if (ordner.isEmpty) continue;
    if (ordner.length == e.ordner.length) {
      bestand.add(e);
      continue;
    }
    var angaben = e.angaben;
    for (final o in e.ordner.where(ziele.contains)) {
      final passend = [for (final i in stellen[(e.card.id, o)] ?? const <int>[]) if (mengen[i] > 0) i];
      if (passend.isEmpty) continue;
      final zeile = passend.where((i) => zeilen[i].angaben == angaben).firstOrNull ?? passend.first;
      mengen[zeile]--;
      angaben = zeilen[zeile].angaben;
      ordner.add(o);
    }
    bestand.add(e.mit(ordner: [for (final o in e.ordner) if (ordner.contains(o)) o], angaben: angaben));
  }
  return (bestand: bestand, mengen: mengen);
}

/// Nimmt [ordnerAendern] zurueck und gibt an, wie viele Karten wieder stehen, wo sie waren. Was
/// seither geaendert wurde oder nur noch in geloeschte Ordner zurueckkoennte, bleibt.
int ordnerZurueck(
  List<CollectionEntry> sammlung,
  Map<CollectionEntry, List<String>> herkunft,
  Set<String> vorhanden,
) {
  var zurueck = 0;
  for (final (i, e) in sammlung.indexed) {
    final alt = herkunft[e]?.where(vorhanden.contains).toList();
    if (alt == null || alt.isEmpty) continue;
    sammlung[i] = e.mit(ordner: alt);
    zurueck++;
  }
  return zurueck;
}
