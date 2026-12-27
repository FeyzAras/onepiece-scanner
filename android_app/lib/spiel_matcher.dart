import 'angaben.dart';
import 'card_matcher.dart';
import 'card_model.dart';
import 'druck_karte.dart';
import 'final_fantasy.dart';

/// Erkennung und Nachschlagen fuer Magic, Pokémon, Lorcana, Fusion World und Final Fantasy.
///
/// Jedes Spiel druckt etwas anderes auf seine Karten:
///
/// * Magic: seit 2014 Nummer, Setkuerzel und Sprache in winziger Schrift unten links
///   ("R 0266 / NEO • EN"), davor hoechstens "123/249" und das Copyright-Jahr. Der Name
///   oben ist gross und verlaesslich, sagt aber nicht, welche Ausgabe es ist.
/// * Pokémon: "080/198", seit Karmesin & Purpur mit Setkuerzel davor. Nummer und Gesamtzahl
///   allein passen oft auf mehrere Sets - mit dem Namen zusammen bleiben von 21.439 Karten
///   nur 98 mehrdeutig.
/// * Lorcana: "102/204 • EN • 7", die letzte Zahl ist das Set.
/// * Fusion World: eine eindeutige Nummer wie bei One Piece.
/// * Final Fantasy: ebenso, aber winzig unten in der Mitte ("30-076L"). Ob eine Karte Full Art
///   ist, verraet der Text nicht - uebernommen wird die normale.
///
/// Uebernommen wird nur, was es im Katalog wirklich gibt.
class SpielMatcher implements CardMatcher {
  final SpielKatalog katalog;

  SpielMatcher(this.katalog);

  @override
  List<OpCard> get cards => katalog.karten;

  @override
  OpCard? byId(String id) => katalog.karte(id);

  @override
  OpCard? byProductId(int idProduct) => katalog.produkt(idProduct);

  @override
  List<OpCard> ausgabenVon(OpCard card) => card is DruckKarte ? card.karte.drucke : [card];

  /// Fassungen desselben Drucks: normal und Foil. Bei Fusion World alle Motive der Nummer.
  @override
  List<OpCard> variantsOf(OpCard card) {
    if (card is! DruckKarte) return [card];
    if (!katalog.spiel.vieleAusgaben) {
      return [...card.karte.drucke]..sort((a, b) {
          final m = a.motivIndex.compareTo(b.motivIndex);
          return m != 0 ? m : a.ordnung.compareTo(b.ordnung);
        });
    }
    // Nicht ueber baseId: Die laesst bei Final Fantasy das "-ALT" einer Full-Art-Karte weg
    final normal = card.foil ? (card.set.nummer(card.nr) ?? card) : card;
    final foil = katalog.foilVon(normal);
    return foil == null || foil == normal ? [normal] : [normal, foil];
  }

  @override
  MatchOutcome match(String ocrText, {String? cameraHash}) {
    final g = _Gelesen(ocrText);
    if (g.leer) return const MatchOutcome();
    return switch (katalog.spiel.id) {
      'mtg' => _magic(g),
      'pkm' => _pokemon(g),
      'lor' => _lorcana(g),
      'fw' => _fusionWorld(g),
      'ff' => _finalFantasy(g),
      _ => const MatchOutcome(),
    };
  }

  /// Sucht eine Kartennummer in beliebigem Text - fuer den Import von Listen.
  @override
  String? findNumber(String text) {
    if (katalog.spiel.id == 'fw') return _fusionNummer(text.toUpperCase());
    if (katalog.spiel.id == 'ff') return FfNummern.finde(text, katalog)?.baseId;
    for (final m in _idRe.allMatches(text.toUpperCase())) {
      final genau = katalog.jeCode[m.group(1)!];
      final nr = m.group(2)!;
      for (final set in genau != null ? [genau] : _jeKuerzel[m.group(1)!] ?? const <SpielSet>[]) {
        final karte = set.nummer(nr) ?? set.aufgedruckt(nr).firstOrNull;
        if (karte != null) return karte.baseId;
      }
    }
    return null;
  }

  static final _idRe = RegExp(r'([A-Z0-9_.]{2,9})[ \-#:]+([A-Z]{0,4}[\-]?\d{1,4}[A-Z★†]?)(?![A-Z0-9])');

  /// Aufgedrucktes Kuerzel -> Sets, das groesste zuerst. Meist ist es eines, "30C" tragen zwei.
  late final Map<String, List<SpielSet>> _jeKuerzel = () {
    final m = <String, List<SpielSet>>{};
    for (final s in katalog.sets) {
      if (s.kuerzel.isNotEmpty) m.putIfAbsent(s.kuerzel.toUpperCase(), () => []).add(s);
    }
    for (final l in m.values) {
      l.sort((a, b) => b.karten.length.compareTo(a.karten.length));
    }
    return m;
  }();

  // ------------------------------------------------------------------------ Magic

  static const _sprachen = 'EN|DE|FR|IT|ES|SP|PT|JA|JP|KO|KR|RU|CS|CT|PH|ZH|ZHS|ZHT';
  static final _setSpracheRe = RegExp('\\b([A-Z0-9]{3,6}?)[^A-Za-z0-9\\n]{0,4}($_sprachen)\\b');
  static final _setWortRe = RegExp(r'\b[A-Z0-9]{3,6}\b');
  static final _nummerGesamtRe = RegExp(r'\b(\d{1,4})\s?/\s?\d{2,4}\b');
  static final _nummerSeltenRe = RegExp(r'\b[CURMSTLB]\s?(\d{3,4})\b');
  static final _nummerNullRe = RegExp(r'\b(0\d{2,3})\b');
  static final _zahlRe = RegExp(r'\b\d{1,4}\b');

  SpielSet? _set(String kuerzel) =>
      katalog.jeCode[kuerzel] ?? katalog.jeCode[kuerzel.replaceAll('O', '0')] ?? katalog.jeCode[kuerzel.replaceAll('0', 'O')];

  MatchOutcome _magic(_Gelesen g) {
    final stark = <SpielSet>{};
    final schwach = <SpielSet>{};
    final sprachen = <SpielSet, Sprache?>{};
    for (final m in _setSpracheRe.allMatches(g.roh)) {
      final s = _set(m.group(1)!);
      if (s == null) continue;
      stark.add(s);
      sprachen[s] = Sprache.ausText(m.group(2)!);
    }
    for (final m in _setWortRe.allMatches(g.roh)) {
      final s = _set(m.group(0)!);
      if (s != null) schwach.add(s);
    }
    final sicherNr = <String>{
      for (final m in _nummerGesamtRe.allMatches(g.roh)) nummerKurz(m.group(1)!),
      for (final m in _nummerSeltenRe.allMatches(g.roh)) nummerKurz(m.group(1)!),
      for (final m in _nummerNullRe.allMatches(g.roh)) nummerKurz(m.group(1)!),
    };
    final vielleichtNr = {for (final m in _zahlRe.allMatches(g.roh)) nummerKurz(m.group(0)!)};
    final jahr = g.jahr;

    int punkte(DruckKarte d) {
      var p = 0;
      if (stark.contains(d.set)) {
        p += 5;
      } else if (schwach.contains(d.set)) {
        p += 2;
      }
      final nr = nummerKurz(d.nr);
      if (sicherNr.contains(nr)) {
        p += 3;
      } else if (vielleichtNr.contains(nr)) {
        p += 1;
      }
      if (jahr != null) {
        final abstand = (d.set.jahr - jahr).abs();
        if (abstand == 0) p += 2;
        if (abstand == 1) p += 1;
      }
      return p;
    }

    final namen = _namen(g);
    MatchResult? bestes;
    var bestesGewicht = -1;
    for (final n in namen) {
      final karte = katalog.spielkarten[n.platz];
      final wahl = _besterDruck(karte.drucke, punkte);
      final gewicht = wahl.punkte * 10 + n.gewicht;
      if (gewicht <= bestesGewicht) continue;
      bestesGewicht = gewicht;
      final einzig = karte.drucke.length == 1;
      final sicher = einzig || (wahl.eindeutig && wahl.punkte >= 3);
      bestes = MatchResult(
        wahl.karte,
        true,
        karte.drucke,
        einzig ? ArtworkPick.single : (sicher ? ArtworkPick.byImage : ArtworkPick.fallback),
        sicher: sicher,
        punkte: wahl.punkte,
      );
    }
    if (bestes != null) return MatchOutcome(match: _mitSprache(bestes, g, sprachen));

    // Kein Name lesbar, aber Setkuerzel mit Sprache und eine Nummer: Das reicht
    final treffer = <DruckKarte>{
      for (final s in stark)
        for (final nr in sicherNr) ...s.aufgedruckt(nr),
    };
    if (treffer.length == 1) {
      final k = treffer.single;
      return MatchOutcome(
        match: _mitSprache(MatchResult(k, false, k.karte.drucke, ArtworkPick.byImage, punkte: 8), g, sprachen),
      );
    }
    return const MatchOutcome();
  }

  /// Der Druck mit den meisten Punkten. Bei Gleichstand der, den man am ehesten in der Hand
  /// hat: normale Fassung, schon erschienen, auf Cardmarket gefuehrt, neueste Ausgabe.
  static ({DruckKarte karte, int punkte, bool eindeutig}) _besterDruck(
    List<DruckKarte> drucke,
    int Function(DruckKarte d) punkte,
  ) {
    final heute = DateTime.now().toIso8601String().substring(0, 10);
    int neben(DruckKarte d) =>
        (d.set.datum.compareTo(heute) <= 0 ? 4 : 0) + (d.fassungen & 1 != 0 ? 2 : 0) + (d.idProduct != 0 ? 1 : 0);
    var beste = drucke.first;
    var hoechste = punkte(beste);
    var gleich = 1;
    for (final d in drucke.skip(1)) {
      final p = punkte(d);
      if (p > hoechste) {
        beste = d;
        hoechste = p;
        gleich = 1;
      } else if (p == hoechste) {
        gleich++;
        if (neben(d) > neben(beste)) beste = d;
      }
    }
    return (karte: beste, punkte: hoechste, eindeutig: gleich == 1);
  }

  /// Kartennamen, die am Anfang einer gelesenen Zeile stehen, wahrscheinlichster zuerst.
  ///
  /// Nur am Zeilenanfang: Im Regeltext stehen staendig Namen anderer Karten.
  List<({int platz, int gewicht})> _namen(_Gelesen g) {
    final gewicht = <int, int>{};
    void merke(List<int> plaetze, int laenge, int zeile) {
      final p = laenge + (zeile == 0 ? 12 : (zeile < 3 ? 8 : 0));
      for (final i in plaetze) {
        if (p > (gewicht[i] ?? -1)) gewicht[i] = p;
      }
    }

    final zeilen = g.gefaltet;
    for (var i = 0; i < zeilen.length && i < 30; i++) {
      final woerter = zeilen[i].split(' ');
      if (i + 1 < zeilen.length) {
        // Langer Name auf zwei Zeilen
        final zusammen = '${zeilen[i]} ${zeilen[i + 1]}';
        final t = katalog.jeName[zusammen];
        if (t != null) merke(t, zusammen.length, i);
      }
      suche:
      for (var von = 0; von < 3 && von < woerter.length; von++) {
        for (var bis = woerter.length < von + 10 ? woerter.length : von + 10; bis > von; bis--) {
          final wort = woerter.sublist(von, bis).join(' ');
          if (wort.length < 3) break;
          final t = katalog.jeName[wort];
          if (t == null) continue;
          // Ein einzelnes Wort in einer langen Zeile ist Regeltext, kein Titel
          if (bis - von == 1 && wort.length * 2 < zeilen[i].length) continue;
          merke(t, wort.length, i);
          break suche;
        }
      }
    }
    if (gewicht.isEmpty) {
      for (var i = 0; i < zeilen.length && i < 4; i++) {
        final t = _aehnlicherName(zeilen[i]);
        if (t != null) merke(t, zeilen[i].length ~/ 2, i);
        if (gewicht.isNotEmpty) break;
      }
    }
    final liste = [for (final e in gewicht.entries) (platz: e.key, gewicht: e.value)]
      ..sort((a, b) => b.gewicht.compareTo(a.gewicht));
    return liste.take(8).toList();
  }

  /// Namen nach Laenge mit ihrer Buchstabenmaske - fuer die Suche mit einem Lesefehler.
  late final Map<int, List<({String name, int maske})>> _nachLaenge = () {
    final m = <int, List<({String name, int maske})>>{};
    for (final n in katalog.jeName.keys) {
      if (n.length >= 6) m.putIfAbsent(n.length, () => []).add((name: n, maske: buchstabenMaske(n)));
    }
    return m;
  }();

  /// Ein Name, der bis auf ein, zwei falsch gelesene Buchstaben am Anfang der Zeile steht.
  /// Null, wenn keiner oder mehrere passen.
  List<int>? _aehnlicherName(String zeile) {
    final woerter = zeile.split(' ');
    for (var bis = woerter.length < 8 ? woerter.length : 8; bis > 0; bis--) {
      final text = woerter.take(bis).join(' ');
      if (text.length < 6) return null;
      if (bis < woerter.length && text.length * 2 < zeile.length) return null;
      final erlaubt = text.length >= 12 ? 2 : 1;
      final maske = buchstabenMaske(text);
      String? treffer;
      var mehrere = false;
      for (var l = text.length - erlaubt; l <= text.length + erlaubt; l++) {
        for (final (name: n, maske: m) in _nachLaenge[l] ?? const <({String name, int maske})>[]) {
          if (maskenAbstandHoechstens(maske, m, 2 * erlaubt) && abstandHoechstens(text, n, erlaubt)) {
            if (treffer != null && treffer != n) mehrere = true;
            treffer = n;
          }
        }
      }
      if (treffer != null && !mehrere) return katalog.jeName[treffer];
      if (mehrere) return null;
    }
    return null;
  }

  // ------------------------------------------------------------------------ Pokémon

  static final _bruchRe = RegExp(r'\b([A-Z]{0,4})(\s?)([\dOIl]{1,3}[a-z]?)\s?/\s?([A-Z]{0,4})\s?([\dOIl]{1,3})\b');
  static final _promoRe = RegExp(r'\b(SWSH|SM|XY|BW|HGSS|DP)\s?(\d{1,3}[a-z]?)\b');

  static String _ziffern(String s) => s.replaceAll('O', '0').replaceAll('I', '1').replaceAll('l', '1');

  MatchOutcome _pokemon(_Gelesen g) {
    final kandidaten = <DruckKarte, int>{};
    void gib(Iterable<DruckKarte> karten, int punkte) {
      for (final k in karten) {
        if (punkte > (kandidaten[k] ?? -1)) kandidaten[k] = punkte;
      }
    }

    for (final m in _bruchRe.allMatches(g.roh)) {
      final kopf = m.group(1)!, zahl = _ziffern(m.group(3)!), gesamt = int.tryParse(_ziffern(m.group(5)!)) ?? 0;
      // Buchstaben mit Abstand davor gehoeren meist zu etwas anderem: "DE 063/198", "120 KP"
      // am Ende der Zeile darueber
      final ohneKopf = m.group(4)!.isEmpty && (kopf.isEmpty || m.group(2)!.isNotEmpty);
      for (final s in katalog.sets) {
        if (ohneKopf && gesamt > 0 && s.gesamt == gesamt) gib(s.aufgedruckt(zahl), 3);
        // "TG07/TG30": Die Karten stecken im Hauptset oder in einem eigenen
        if (kopf.isNotEmpty) gib(s.aufgedruckt('$kopf$zahl'), 3);
      }
    }
    for (final m in _promoRe.allMatches(g.roh)) {
      final nr = '${m.group(1)}${m.group(2)}';
      for (final s in katalog.sets) {
        gib(s.aufgedruckt(nr), 3);
      }
    }

    // Setkuerzel: mit Sprache dahinter ("SVI EN") verlaesslich, allein nur ein Hinweis
    final stark = <SpielSet>{};
    final schwach = <SpielSet>{};
    final sprachen = <SpielSet, Sprache?>{};
    for (final m in RegExp(r'\b([A-Z0-9]{2,5}?)[^A-Za-z0-9\n]{0,3}(EN|DE|FR|IT|ES|PT)\b[^\dA-Za-z\n]{0,4}(\d{1,3})?').allMatches(g.roh)) {
      for (final s in _jeKuerzel[m.group(1)!] ?? const <SpielSet>[]) {
        stark.add(s);
        sprachen[s] = Sprache.ausText(m.group(2)!);
        // "SVP EN 012": Promos haben keine Gesamtzahl
        if (m.group(3) != null) gib(s.aufgedruckt(m.group(3)!), 3);
      }
    }
    for (final m in RegExp(r'\b[A-Z0-9]{2,5}\b').allMatches(g.roh)) {
      schwach.addAll(_jeKuerzel[m.group(0)!] ?? const []);
    }
    return _ausKandidaten(g, kandidaten, stark, schwach, sprachen);
  }

  // ------------------------------------------------------------------------ Lorcana

  static final _lorcanaRe =
      RegExp(r'\b([\dOIl]{1,3})\s?/\s?([\dOIl]{1,3}|[PCQD]\d{1,2})\b(?:[^A-Za-z0-9\n]{0,4}(EN|DE|FR|IT|JA|JP|ZH)(?![A-Za-z])[^A-Za-z0-9\n]{0,4}(\d{1,2}|Q\d)?)?');

  MatchOutcome _lorcana(_Gelesen g) {
    final kandidaten = <DruckKarte, int>{};
    final stark = <SpielSet>{};
    final sprachen = <SpielSet, Sprache?>{};
    for (final m in _lorcanaRe.allMatches(g.roh)) {
      final nr = _ziffern(m.group(1)!), hinten = m.group(2)!, setNr = m.group(4);
      final sprache = m.group(3) == null ? null : Sprache.ausText(m.group(3)!);
      final promo = katalog.jeCode[hinten];
      final genannt = setNr == null ? null : katalog.jeCode[setNr.startsWith('Q') ? setNr : 'S$setNr'];
      if (promo != null) {
        stark.add(promo);
        sprachen[promo] = sprache;
        for (final k in promo.aufgedruckt(nr)) {
          kandidaten[k] = 3;
        }
        continue;
      }
      final gesamt = int.tryParse(_ziffern(hinten)) ?? 0;
      for (final s in katalog.sets) {
        if (gesamt == 0 || s.gesamt != gesamt) continue;
        if (s == genannt) stark.add(s);
        sprachen[s] ??= sprache;
        for (final k in s.aufgedruckt(nr)) {
          kandidaten[k] = 3;
        }
      }
    }
    if (kandidaten.isNotEmpty) return _ausKandidaten(g, kandidaten, stark, const {}, sprachen);

    // Nur der Name: Titel und Untertitel muessen beide dastehen, und nur eine Karte darf passen
    final treffer = <SpielKarte>[];
    for (final e in _titelUndUntertitel) {
      if (!e.namen.any((teile) => teile.every(g.stehtUngefaehr))) continue;
      treffer.add(e.karte);
      if (treffer.length > 1) break;
    }
    if (treffer.length != 1) return const MatchOutcome();
    final karte = treffer.single;
    final wahl = _besterDruck(karte.drucke, (d) => d.set.gesamt > 0 && (int.tryParse(d.nr) ?? 999) <= d.set.gesamt ? 1 : 0);
    final einzig = karte.drucke.length == 1;
    return MatchOutcome(
      match: _mitSprache(
        MatchResult(wahl.karte, true, karte.drucke, einzig ? ArtworkPick.single : ArtworkPick.fallback, sicher: einzig),
        g,
      ),
    );
  }

  /// Karten mit Untertitel und ihre gefalteten Namensteile, einmal aufbereitet.
  late final _titelUndUntertitel = [
    for (final k in katalog.spielkarten)
      if (k.name.contains(' - ')) (karte: k, namen: [for (final n in [k.name, ?k.nameDe]) _namensTeile(n)]),
  ];

  // ------------------------------------------------------------------------ Pokémon und Lorcana gemeinsam

  /// Entscheidet unter Karten, deren aufgedruckte Nummer gelesen wurde, mit Name und
  /// Setkuerzel. Steht im Bild der Name einer anderen Karte, war die Nummer falsch gelesen.
  MatchOutcome _ausKandidaten(
    _Gelesen g,
    Map<DruckKarte, int> kandidaten,
    Set<SpielSet> stark,
    Set<SpielSet> schwach,
    Map<SpielSet, Sprache?> sprachen,
  ) {
    final bewertet = <({DruckKarte karte, int punkte, bool name})>[];
    for (final e in kandidaten.entries) {
      final set = e.key.set;
      final name = _nameSteht(e.key.karte, g);
      bewertet.add((
        karte: e.key,
        name: name > 0,
        punkte: e.value +
            (name > 0 ? 4 + name : 0) +
            (stark.contains(set) ? 5 : (schwach.contains(set) ? 2 : 0)) +
            (g.jahr != null && (set.jahr - g.jahr!).abs() <= 1 ? 1 : 0),
      ));
    }
    if (bewertet.isNotEmpty) {
      bewertet.sort((a, b) {
        final p = b.punkte.compareTo(a.punkte);
        return p != 0 ? p : a.karte.ordnung.compareTo(b.karte.ordnung);
      });
      final beste = bewertet.first;
      final gleich = bewertet.where((b) => b.punkte == beste.punkte).length;
      final genug = beste.name || stark.contains(beste.karte.set) || (bewertet.length == 1 && !_fremderName(beste.karte, g));
      if (genug) {
        final drucke = beste.karte.karte.drucke;
        return MatchOutcome(
          match: _mitSprache(
            MatchResult(
              beste.karte,
              beste.name,
              drucke,
              gleich > 1 ? ArtworkPick.fallback : (drucke.length > 1 ? ArtworkPick.byImage : ArtworkPick.single),
              sicher: gleich == 1,
              punkte: beste.punkte,
            ),
            g,
            sprachen,
          ),
        );
      }
    }
    final name = _namen(g).firstOrNull;
    return MatchOutcome(nameOnlyHint: name == null ? null : _anzeigeName(katalog.spielkarten[name.platz]));
  }

  static String _anzeigeName(SpielKarte k) => k.nameDe ?? k.name;

  bool _fremderName(DruckKarte k, _Gelesen g) {
    final namen = _namen(g);
    return namen.isNotEmpty && !namen.any((n) => katalog.spielkarten[n.platz].name == k.name);
  }

  static List<String> _namensTeile(String name) => [
        for (final t in name.contains(' - ') ? name.split(' - ') : [name.split(' // ').first]) falte(t),
      ];

  List<String> _teileVon(String name) => _namensTeile(katalog.spiel.id == 'ff' ? ohneKlammern(name) : name);

  /// Traegt die Sprache ein: das Kuerzel hinter dem Set ("NEO • DE"), sonst der Name, wenn nur
  /// der deutsche oder nur der englische dasteht.
  MatchResult _mitSprache(MatchResult r, _Gelesen g, [Map<SpielSet, Sprache?> sprachen = const {}]) {
    final druck = r.card as DruckKarte, kuerzel = sprachen[druck.set];
    if (kuerzel != null) return r.mitSprache(kuerzel, sicher: true);
    final deutsch = druck.karte.nameDe;
    if (deutsch == null) return r;
    final istDe = _teileVon(deutsch).every(g.steht);
    if (istDe == _teileVon(druck.karte.name).every(g.steht)) return r;
    return r.mitSprache(istDe ? Sprache.de : Sprache.en, sicher: istDe);
  }

  /// Steht der Name der Karte im gelesenen Text, englisch oder deutsch? 2 = woertlich,
  /// 1 = mit kleinen Lesefehlern, 0 = nein.
  int _nameSteht(SpielKarte k, _Gelesen g) {
    var beste = 0;
    for (final name in [k.name, ?k.nameDe]) {
      final teile = _teileVon(name);
      if (teile.every(g.steht)) return 2;
      if (teile.every(g.stehtUngefaehr)) beste = 1;
    }
    return beste;
  }

  // ------------------------------------------------------------------------ Fusion World

  static final _fusionRe = RegExp(r'\b([A-Z0-9]{1,5})\s*[-–—_.·]\s*([\dOI]{2,3})\b');
  static final _mastersRe = RegExp(r'\b(?:BT|TB|SD|EX|DB|XD|EB)\d{0,2}\s?-\s?\d{2,3}\b');
  static const _fusionKoepfe = ['FB', 'FS', 'SB', 'ST', 'FP', 'E'];

  MatchOutcome _fusionWorld(_Gelesen g) {
    final gross = g.roh.toUpperCase();
    final nummer = _fusionNummer(gross);
    if (nummer == null) {
      if (_mastersRe.hasMatch(gross)) {
        return const MatchOutcome(hinweis: 'Diese Karte gehört zu Dragon Ball Super „Masters" – die App kennt bisher nur Fusion World');
      }
      return const MatchOutcome();
    }
    final varianten = variantsOf(katalog.karte(nummer)!);
    final karte = varianten.first as DruckKarte;
    return MatchOutcome(
      match: MatchResult(
        karte,
        _nameSteht(karte.karte, g) > 0,
        varianten,
        varianten.length > 1 ? ArtworkPick.fallback : ArtworkPick.single,
      ),
    );
  }

  String? _fusionNummer(String gross) {
    for (final m in _fusionRe.allMatches(gross)) {
      final teile = RegExp(r'^([A-Z0-9]*?)([0-9O]{0,2})$').firstMatch(m.group(1)!);
      if (teile == null) continue;
      final ziffern = teile.group(2)!.replaceAll('O', '0');
      final roh = teile.group(1)!;
      final hinten = _ziffern(m.group(2)!);
      final koepfe = _fusionKoepfe.contains(roh)
          ? [roh]
          // "F8" oder "PB" statt "FB": hoechstens ein Zeichen falsch
          : [for (final k in _fusionKoepfe) if (k.length == roh.length && k.length > 1 && abstandHoechstens(k, roh, 1)) k];
      for (final kopf in koepfe) {
        for (final id in [
          if (ziffern.isNotEmpty) '$kopf${ziffern.padLeft(2, '0')}-$hinten',
          '$kopf-$hinten',
        ]) {
          if (katalog.karte(id) != null) return id;
        }
      }
    }
    return null;
  }

  // ------------------------------------------------------------------------ Final Fantasy

  MatchOutcome _finalFantasy(_Gelesen g) {
    final gelesen = [
      for (final n in FfNummern.lesen(g.roh, katalog)) (nummer: n, name: _nameSteht(n.druck.karte, g) > 0),
    ];
    // Ohne lesbaren Namen muss wenigstens der Buchstabe hinter der Nummer stimmen
    final beste = gelesen.where((e) => e.name).firstOrNull ??
        gelesen.where((e) => e.nummer.selten && !_andererTitel(e.nummer.druck.karte, g)).firstOrNull;
    if (beste == null) {
      final name = _namen(g).firstOrNull;
      return MatchOutcome(nameOnlyHint: name == null ? null : ohneKlammern(katalog.spielkarten[name.platz].name));
    }
    var druck = beste.nummer.druck;
    if (beste.nummer.hinten) {
      // Ein Nachdruck, dessen eigene Nummer vor dem Schraegstrich nicht lesbar war
      druck = druck.karte.drucke.where((d) => d.set != druck.set && !d.nr.contains('-ALT')).firstOrNull ?? druck;
    }
    final drucke = druck.karte.drucke;
    final motive = drucke.where((d) => d.set == druck.set && d.baseId == druck.baseId).length;
    return MatchOutcome(
      match: _mitSprache(
        MatchResult(
          druck,
          beste.name,
          drucke,
          drucke.length == 1 ? ArtworkPick.single : (motive > 1 ? ArtworkPick.fallback : ArtworkPick.byImage),
          sicher: beste.name && !beste.nummer.hinten,
          punkte: (beste.name ? 4 : 0) + (beste.nummer.selten ? 1 : 0) + (beste.nummer.hinten ? 0 : 3),
        ),
        g,
      ),
    );
  }

  /// Steht oben im Bild der Name einer anderen Karte?
  bool _andererTitel(SpielKarte karte, _Gelesen g) {
    final titel = [for (final z in g.gefaltet.take(3)) ...?katalog.jeName[z]];
    return titel.isNotEmpty && !titel.contains(karte.platz);
  }
}

/// Der gelesene Text, einmal aufbereitet.
class _Gelesen {
  final String roh;

  /// Nicht leere Zeilen, gefaltet.
  final List<String> gefaltet;
  final String _alles;
  late final Set<String> _woerter = _alles.split(' ').toSet();

  _Gelesen._(this.roh, this.gefaltet) : _alles = ' ${gefaltet.join(' ')} ';

  factory _Gelesen(String text) => _Gelesen._(text, [
        for (final z in text.split('\n'))
          if (falte(z) case final f when f.isNotEmpty) f,
      ]);

  bool get leer => gefaltet.isEmpty;

  /// Juengstes Jahr im Copyright-Vermerk ("1993-2010" -> 2010).
  late final int? jahr = () {
    int? bestes;
    final bis = DateTime.now().year + 1;
    for (final m in RegExp(r'(?<!\d)(?:19|20)\d{2}(?!\d)').allMatches(roh)) {
      final j = int.parse(m.group(0)!);
      if (j >= 1993 && j <= bis && (bestes == null || j > bestes)) bestes = j;
    }
    return bestes;
  }();

  /// Steht der gefaltete Name woertlich im Text?
  bool steht(String name) => name.isNotEmpty && _alles.contains(' $name ');

  /// Steht er Wort fuer Wort da, mit hoechstens ein, zwei falschen Buchstaben je laengerem
  /// Wort? Namen aus lauter kurzen Woertern ("Ho-Oh") gelten nur woertlich.
  bool stehtUngefaehr(String name) {
    if (steht(name)) return true;
    final woerter = name.split(' ');
    if (!woerter.any((w) => w.length >= 4)) return false;
    return woerter.every((w) =>
        _woerter.contains(w) ||
        w.length < 3 ||
        (w.length >= 5 && _woerter.any((x) => abstandHoechstens(w, x, w.length >= 9 ? 2 : 1))));
  }
}

/// Welche Buchstaben und Ziffern in einem gefalteten Text vorkommen, ein Bit je Zeichen.
int buchstabenMaske(String text) {
  var m = 0;
  for (var i = 0; i < text.length; i++) {
    final c = text.codeUnitAt(i);
    if (c >= 0x61 && c <= 0x7A) {
      m |= 1 << (c - 0x61);
    } else if (c >= 0x30 && c <= 0x39) {
      m |= 1 << (26 + c - 0x30);
    }
  }
  return m;
}

/// Hoechstens [grenze] Bits verschieden? Ein Lesefehler aendert hoechstens zwei (ein Zeichen
/// verschwindet, eins kommt dazu). Was hier durchfaellt, kann also nicht aehnlich genug sein -
/// das spart bei Magic die genaue Rechnung fuer fast alle der 37.000 Namen.
bool maskenAbstandHoechstens(int a, int b, int grenze) {
  var x = a ^ b;
  for (var i = 0; i <= grenze; i++) {
    if (x == 0) return true;
    x &= x - 1;
  }
  return false;
}

/// Unterscheiden sich zwei Texte um hoechstens [grenze] Einfuegungen, Loeschungen oder
/// Ersetzungen?
bool abstandHoechstens(String a, String b, int grenze) {
  if ((a.length - b.length).abs() > grenze) return false;
  // Gemeinsamen Anfang und gemeinsames Ende abziehen - danach bleibt meist fast nichts
  var von = 0;
  while (von < a.length && von < b.length && a.codeUnitAt(von) == b.codeUnitAt(von)) {
    von++;
  }
  var ea = a.length, eb = b.length;
  while (ea > von && eb > von && a.codeUnitAt(ea - 1) == b.codeUnitAt(eb - 1)) {
    ea--;
    eb--;
  }
  final la = ea - von, lb = eb - von;
  if (la == 0 || lb == 0) return la + lb <= grenze;
  if (grenze == 1) return la == 1 && lb == 1;
  var vorige = List<int>.generate(lb + 1, (i) => i);
  for (var i = 1; i <= la; i++) {
    final zeile = List<int>.filled(lb + 1, i);
    var kleinste = i;
    for (var j = 1; j <= lb; j++) {
      final gleich = a.codeUnitAt(von + i - 1) == b.codeUnitAt(von + j - 1);
      var w = vorige[j - 1] + (gleich ? 0 : 1);
      if (vorige[j] + 1 < w) w = vorige[j] + 1;
      if (zeile[j - 1] + 1 < w) w = zeile[j - 1] + 1;
      zeile[j] = w;
      if (w < kleinste) kleinste = w;
    }
    if (kleinste > grenze) return false;
    vorige = zeile;
  }
  return vorige[lb] <= grenze;
}
