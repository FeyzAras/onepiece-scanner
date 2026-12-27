import 'dart:async';

import 'package:camera/camera.dart';
import 'package:camera_platform_interface/camera_platform_interface.dart' show CameraPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'angaben.dart';
import 'card_matcher.dart';
import 'image_hash.dart';
import 'scan_ablauf.dart';
import 'sparsame_kamera.dart';
import 'spiel.dart';
import 'widgets.dart';

/// Abstand zwischen zwei ausgewerteten Bildern, solange nichts erkannt ist.
const Duration kFrameInterval = Duration(milliseconds: 350);

/// Wurde gerade eine Karte gelesen, folgt die Bestaetigung sofort - das ist die Zeit, die man
/// mit der Karte in der Hand wartet.
const Duration kFrameIntervalPruefung = Duration(milliseconds: 120);

/// Antwortet die Texterkennung so lange nicht, wird sie neu gestartet - sonst stuende der
/// Scanner bis zum Neustart der App. Danach bekommt sie doppelt so viel Zeit: Vielleicht hing
/// sie gar nicht, sondern das Handy ist nur langsam, und dann kaeme sie sonst nie ans Ziel.
const Duration kErkennungLimit = Duration(seconds: 8);
const Duration kKameraLimit = Duration(seconds: 12);

/// Breite des Sucherrahmens im Verhaeltnis zur Bildschirmbreite, und wie weit er
/// nach oben versetzt ist. Dieselben Werte nutzt der Bildausschnitt fuer den
/// Artwork-Vergleich, damit beide denselben Bereich meinen.
const double kFrameWidthFraction = 0.68;
const double kFrameVerticalShift = -0.10;

class ScannerView extends StatefulWidget {
  final Spiel spiel;
  final CardMatcher? matcher;
  final String activeFolderName;
  final void Function(MatchResult result) onScanned;
  final VoidCallback onPickFolder;

  /// Karte per Name suchen - fuer Karten, die sich nicht scannen lassen. Null = kein Knopf.
  final VoidCallback? onKarteSuchen;

  /// true, solange der Reiter sichtbar ist. Sonst ist die Kamera aus: kein Akkuverbrauch,
  /// und vor allem keine Karten, die unbemerkt im Hintergrund aufgenommen werden.
  final bool aktiv;

  /// Ueber den Bedienknoepfen: die zuletzt gescannte Karte mit Plus und Minus.
  final Widget? leiste;

  /// Werden Karten gerade als Foil bzw. Reverse Holo aufgenommen? Am Kamerabild ist das nicht
  /// zu erkennen. Ohne [onFoil] fehlt der Schalter.
  final bool foilAn;
  final ValueChanged<bool>? onFoil;

  /// Sprache und Zustand, mit denen neue Karten aufgenommen werden. Ohne [onVorgabe] kein Knopf.
  final Angaben vorgabe;
  final VoidCallback? onVorgabe;

  const ScannerView({
    super.key,
    this.spiel = Spiel.onePiece,
    required this.matcher,
    required this.activeFolderName,
    required this.onScanned,
    required this.onPickFolder,
    this.onKarteSuchen,
    this.aktiv = true,
    this.leiste,
    this.foilAn = false,
    this.onFoil,
    this.vorgabe = Angaben.leer,
    this.onVorgabe,
  });

  @override
  State<ScannerView> createState() => _ScannerViewState();
}

class _ScannerViewState extends State<ScannerView> with WidgetsBindingObserver {
  CameraController? _controller;
  CameraDescription? _camera;
  TextRecognizer _recognizer = _neuerErkenner();
  static TextRecognizer _neuerErkenner() => TextRecognizer(script: TextRecognitionScript.latin);

  /// Gilt fuer alle Spiele, bis die App neu startet.
  static Duration _limit = kErkennungLimit;

  bool _busy = false;
  bool _scanning = true;
  String? _fatalError;
  String? _flash;
  String? _hint;
  DateTime _lastFrame = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _hintAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _flashTimer, _hintTimer;

  late final ScanAblauf _ablauf = ScanAblauf(vieleAusgaben: widget.spiel.vieleAusgaben);

  /// Was in der Statuszeile steht - um nur neu zu zeichnen, wenn sich etwas aendert.
  String _statusText = '';

  /// Liegt eine andere Seite oder ein Dialog darueber? Dann wird nichts aufgenommen.
  bool _verdeckt = false;

  /// Lampe gewuenscht. Bleibt ueber einen Reiterwechsel, nicht ueber das Verlassen der App.
  bool _lampe = false;

  // Diagnose: Kopfzeile lange druecken
  bool _showDiag = false;
  int _framesSeen = 0;
  int _framesAnalyzed = 0;
  int _framesFailed = 0;
  String _imageInfo = '-';
  String _lastOcr = '';
  String _artworkInfo = '-';
  String? _lastError;
  int _dauer = 0;

  bool _imVordergrund = true;
  bool _passtAn = false;

  /// Das Plugin kennt nur eine Kamera: Wird eine freigegeben, waehrend die naechste startet,
  /// reisst sie die neue mit - uebrig blieb ein Ladekreis ohne Ende. Deshalb wartet jeder Start
  /// auf die letzte Freigabe, auch auf die aus einem anderen Spiel.
  static Future<void>? _letzteFreigabe;

  bool get _kameraSoll => mounted && widget.aktiv && _imVordergrund;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_kameraAnpassen());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _verdeckt = !(ModalRoute.isCurrentOf(context) ?? true);
    if (_verdeckt) _ablauf.verwerfen();
  }

  @override
  void didUpdateWidget(covariant ScannerView alt) {
    super.didUpdateWidget(alt);
    if (alt.aktiv != widget.aktiv) unawaited(_kameraAnpassen());
  }

  /// Bringt die Kamera in den Zustand, der jetzt gelten soll. Aendert der sich waehrenddessen,
  /// geht es gleich weiter - Start und Freigabe laufen so nie nebeneinander.
  Future<void> _kameraAnpassen() async {
    if (_passtAn) return;
    _passtAn = true;
    try {
      while (_kameraSoll != (_controller != null)) {
        if (!_kameraSoll) {
          _kameraFreigeben();
        } else if (!await _kameraStarten()) {
          break;
        }
      }
    } finally {
      _passtAn = false;
    }
  }

  /// true, wenn der Start gelungen oder nicht mehr noetig ist.
  Future<bool> _kameraStarten() async {
    CameraController? controller;
    try {
      await _letzteFreigabe;
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw Exception('Keine Kamera gefunden');
      _camera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final neu = controller = CameraController(
        _camera!,
        // Nummer und Setkuerzel sind bei Magic, Pokémon und Lorcana nur gut einen Millimeter
        // hoch - mit 720 Zeilen zu klein fuer die Texterkennung
        widget.spiel.vieleAusgaben ? ResolutionPreset.veryHigh : ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.nv21,
      );
      await neu.initialize().timeout(kKameraLimit);
      // Inzwischen weggewechselt? Dann gar nicht erst laufen lassen.
      if (!_kameraSoll) {
        _freigeben(neu);
        return true;
      }
      SparsameKamera.bildGebraucht = _brauchtBild;
      await neu.startImageStream(_onFrame);
      if (!mounted) {
        _freigeben(neu);
        return true;
      }
      setState(() {
        _controller = neu;
        _fatalError = null;
      });
      if (_lampe) unawaited(_lampeSchalten(true));
      return true;
    } catch (e) {
      if (controller != null) _freigeben(controller);
      if (mounted) {
        setState(() => _fatalError = e is TimeoutException ? 'Die Kamera antwortet nicht.' : e.toString());
      }
      return false;
    }
  }

  /// Kamera aus und freigeben. Eine angefangene Bestaetigung verfaellt - sonst zaehlte
  /// ein Bild von vor dem Wechsel mit einem von danach zusammen.
  void _kameraFreigeben() {
    final controller = _controller;
    _controller = null;
    _ablauf.verwerfen();
    if (mounted) setState(() {});
    if (controller != null) _freigeben(controller);
  }

  static void _freigeben(CameraController controller) {
    late final Future<void> freigabe;
    freigabe = controller.dispose().timeout(const Duration(seconds: 4)).catchError((_) {}).whenComplete(() {
      if (identical(_letzteFreigabe, freigabe)) _letzteFreigabe = null;
    });
    _letzteFreigabe = freigabe;
  }

  /// Schaltet die Lampe des Handys. Ob es eine gibt, zeigt sich erst dabei.
  Future<void> _lampeSchalten(bool an) async {
    final controller = _controller;
    if (controller == null) return;
    var geklappt = true;
    // Das Plugin wirft keinen Fehler, es meldet ihn nur
    final fehler = CameraPlatform.instance.onCameraError(controller.cameraId).listen((_) => geklappt = false);
    try {
      await controller.setFlashMode(an ? FlashMode.torch : FlashMode.off);
      await Future<void>.delayed(Duration.zero);
    } catch (_) {
      geklappt = false;
    }
    unawaited(fehler.cancel());
    if (!mounted || _controller != controller) return;
    setState(() => _lampe = an && geklappt);
    if (an && !geklappt) _hinweisZeigen('Die Lampe lässt sich hier nicht einschalten.');
  }

  /// Wird das naechste Kamerabild ausgewertet? Sonst wird es gar nicht erst umgewandelt.
  bool _brauchtBild() =>
      widget.aktiv &&
      !_verdeckt &&
      _scanning &&
      !_busy &&
      widget.matcher != null &&
      DateTime.now().difference(_lastFrame) >=
          (_ablauf.pruefling(DateTime.now()) == null ? kFrameInterval : kFrameIntervalPruefung);

  void _onFrame(CameraImage image) {
    _framesSeen++;
    if (!_brauchtBild()) return;
    _lastFrame = DateTime.now();
    _busy = true;
    _analyze(image).whenComplete(() {
      _busy = false;
      _statusPruefen();
    });
  }

  /// Zeichnet neu, wenn sich die Statuszeile geaendert hat - auch wenn eine Karte aus dem Bild
  /// verschwindet und nichts mehr gelesen wird.
  void _statusPruefen() {
    if (!mounted) return;
    if (_showDiag || _status().text != _statusText) setState(() {});
  }

  Future<void> _analyze(CameraImage image) async {
    try {
      final input = _toInputImage(image);
      if (input == null) return;
      final recognized = await _recognizer.processImage(input).timeout(_limit);
      _framesAnalyzed++;
      _dauer = DateTime.now().difference(_lastFrame).inMilliseconds;
      final text = recognized.text;
      _lastOcr = text.replaceAll('\n', ' ⏎ ');
      _lastError = null;
      if (text.trim().isEmpty) {
        _ablauf.nichtsGelesen();
        return;
      }

      // Fingerabdruecke der Bilder gibt es nur im Katalog von One Piece
      final cameraHash = widget.spiel.istOnePiece ? _hashOf(image) : null;
      final outcome = widget.matcher!.match(text, cameraHash: cameraHash);
      if (outcome.hasMatch) {
        _handleCandidate(outcome.match!);
      } else {
        final name = outcome.nameOnlyHint;
        _ablauf.nichtsGelesen(name: name, jetzt: DateTime.now());
        _handleNoNumber(outcome.hinweis ?? (name == null ? null : '„$name" erkannt – ${widget.spiel.scanHinweis}'));
      }
    } on TimeoutException {
      _framesFailed++;
      _lastError = 'Texterkennung antwortet nicht seit ${_limit.inSeconds} s - neu gestartet';
      _limit *= 2;
      if (!mounted) return;
      final alt = _recognizer;
      _recognizer = _neuerErkenner();
      unawaited(alt.close().catchError((_) {}));
    } catch (e) {
      _framesFailed++;
      _lastError = e.toString();
    }
  }

  /// Fingerabdruck des Bildausschnitts im Sucherrahmen - entscheidet bei Karten mit
  /// mehreren Artworks, welche Version gemeint ist.
  String? _hashOf(CameraImage image) {
    final camera = _camera;
    if (camera == null || image.planes.isEmpty) return null;
    final rotation = camera.sensorOrientation;
    final rotated = rotation == 90 || rotation == 270;
    final dispW = rotated ? image.height : image.width;
    final dispH = rotated ? image.width : image.height;
    final hash = ImageHash.fromYPlane(
      yPlane: image.planes.first.bytes,
      rowStride: image.planes.first.bytesPerRow,
      width: image.width,
      height: image.height,
      rotationDegrees: rotation,
      crop: CropRect.cardCentered(
        displayAspect: dispW / dispH,
        widthFraction: kFrameWidthFraction,
        verticalShift: kFrameVerticalShift,
      ),
    );
    _artworkInfo = hash ?? '(kein Fingerabdruck)';
    return hash;
  }

  void _handleCandidate(MatchResult result) {
    // Eine Erkennung, die vor dem Reiterwechsel begann, kann danach noch fertig werden
    if (!mounted || !widget.aktiv || _verdeckt) return;
    final (:stand, treffer: bester) = _ablauf.gelesen(result, DateTime.now());
    if (stand != ScanStand.fertig) return;
    widget.onScanned(bester);
    HapticFeedback.mediumImpact();
    setState(() {
      _flash = bester.sicher ? '${bester.card.name} · ${bester.card.id}' : '${bester.card.name} – Ausgabe bitte prüfen';
      _hint = null;
    });
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(milliseconds: 1700), () {
      if (mounted) setState(() => _flash = null);
    });
  }

  void _handleNoNumber(String? hinweis) {
    if (hinweis != null && DateTime.now().difference(_hintAt) >= const Duration(seconds: 2)) _hinweisZeigen(hinweis);
  }

  void _hinweisZeigen(String hinweis) {
    if (!mounted) return;
    _hintAt = DateTime.now();
    setState(() => _hint = hinweis);
    _hintTimer?.cancel();
    _hintTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => _hint = null);
    });
  }

  InputImage? _toInputImage(CameraImage image) {
    final camera = _camera;
    if (camera == null) return null;

    final rotation = InputImageRotationValue.fromRawValue(camera.sensorOrientation);
    if (rotation == null) {
      _lastError = 'Unbekannte Sensordrehung: ${camera.sensorOrientation}';
      return null;
    }

    final rawFormat = image.format.raw;
    final detected = InputImageFormatValue.fromRawValue(rawFormat is int ? rawFormat : -1);
    _imageInfo = '${image.width}x${image.height} · fmt=$rawFormat'
        '${detected != null ? ' (${detected.name})' : ''} · rot=${camera.sensorOrientation}°'
        ' · ${image.planes.length} Ebene(n)';

    Uint8List bytes;
    int bytesPerRow;
    if (image.planes.length == 1) {
      bytes = image.planes.first.bytes;
      bytesPerRow = image.planes.first.bytesPerRow;
    } else if (image.planes.length == 3) {
      bytes = _yuv420ToNv21(image);
      bytesPerRow = image.width;
    } else {
      _lastError = 'Unerwartetes Bildformat: $rawFormat mit ${image.planes.length} Ebenen';
      return null;
    }

    return InputImage.fromBytes(
      bytes: bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: InputImageFormat.nv21,
        bytesPerRow: bytesPerRow,
      ),
    );
  }

  Uint8List _yuv420ToNv21(CameraImage image) {
    final width = image.width;
    final height = image.height;
    final ySize = width * height;
    final out = Uint8List(ySize + ySize ~/ 2);

    final yPlane = image.planes[0];
    var offset = 0;
    for (var row = 0; row < height; row++) {
      out.setRange(offset, offset + width, yPlane.bytes, row * yPlane.bytesPerRow);
      offset += width;
    }

    final uPlane = image.planes[1];
    final vPlane = image.planes[2];
    final uvRowStride = uPlane.bytesPerRow;
    final uvPixelStride = uPlane.bytesPerPixel ?? 1;
    for (var row = 0; row < height ~/ 2; row++) {
      for (var col = 0; col < width ~/ 2; col++) {
        final index = row * uvRowStride + col * uvPixelStride;
        out[offset++] = vPlane.bytes[index];
        out[offset++] = uPlane.bytes[index];
      }
    }
    return out;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      _imVordergrund = false;
    } else if (state == AppLifecycleState.resumed) {
      _imVordergrund = true;
    } else {
      // Ganz verlassen: Beim Wiederkommen soll die Lampe nicht ungefragt angehen
      _lampe = false;
    }
    unawaited(_kameraAnpassen());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _flashTimer?.cancel();
    _hintTimer?.cancel();
    if (SparsameKamera.bildGebraucht == _brauchtBild) SparsameKamera.bildGebraucht = null;
    final controller = _controller;
    _controller = null;
    if (controller != null) _freigeben(controller);
    unawaited(_recognizer.close().catchError((_) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        _cameraLayer(),
        _GuideOverlay(felder: widget.spiel.scanFelder),
        _topBar(),
        if (_flash != null) _flashPill() else if (_hint != null) _hintPill(),
        if (_showDiag) _diagnostics(),
        _controls(),
      ],
    );
  }

  Widget _cameraLayer() {
    if (_fatalError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.videocam_off, size: 48, color: kDim),
              const SizedBox(height: 14),
              const Text('Kamera konnte nicht gestartet werden',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(_fatalError!, style: const TextStyle(color: kDim), textAlign: TextAlign.center),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () {
                  setState(() => _fatalError = null);
                  unawaited(_kameraAnpassen());
                },
                child: const Text('Erneut versuchen'),
              ),
            ],
          ),
        ),
      );
    }

    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const ColoredBox(color: Colors.black, child: Center(child: CircularProgressIndicator()));
    }
    final preview = controller.value.previewSize!;
    return FittedBox(
      fit: BoxFit.cover,
      // Das Bild fuellt die Flaeche und steht je nach Handy oben und unten ueber. Ohne
      // Beschnitt lag es ueber der Kopfzeile mit dem Spielnamen
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: preview.height,
        height: preview.width,
        child: CameraPreview(controller),
      ),
    );
  }

  Widget _topBar() {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: GestureDetector(
        onLongPress: () => setState(() => _showDiag = !_showDiag),
        child: Container(
          padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 10, left: 14, right: 14, bottom: 24),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xA6000000), Colors.transparent],
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: widget.onPickFolder,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: kGold.withValues(alpha: 0.5)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.folder_outlined, size: 16, color: kGold),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text('Scannt in: ${widget.activeFolderName}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.expand_more, size: 16, color: kDim),
                      ],
                    ),
                  ),
                ),
              ),
              if (widget.onFoil != null && widget.spiel.foilName != null) ...[
                const SizedBox(width: 8),
                _foilSchalter(),
              ],
              const SizedBox(width: 6),
              _rundKnopf(
                icon: _lampe ? Icons.flashlight_on : Icons.flashlight_off_outlined,
                hinweis: _lampe ? 'Lampe ausschalten' : 'Lampe einschalten',
                an: _lampe,
                onTap: _controller == null ? null : () => unawaited(_lampeSchalten(!_lampe)),
              ),
              if (widget.onKarteSuchen != null) ...[
                const SizedBox(width: 6),
                _rundKnopf(icon: Icons.search, hinweis: 'Karte per Name suchen', onTap: widget.onKarteSuchen),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _rundKnopf({required IconData icon, required String hinweis, VoidCallback? onTap, bool an = false}) => Material(
        color: an ? kGold : Colors.black.withValues(alpha: 0.45),
        shape: const CircleBorder(),
        child: IconButton(
          onPressed: onTap,
          tooltip: hinweis,
          constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
          icon: Icon(icon, size: 20, color: an ? const Color(0xFF241A00) : (onTap == null ? kDim : kGold)),
        ),
      );

  /// "Neue Karten: Deutsch · NM"
  Widget _vorgabeKnopf() {
    final kurz = widget.vorgabe.kurz;
    return Tooltip(
      message: 'Sprache und Zustand für neue Karten',
      child: Material(
        color: Colors.black.withValues(alpha: 0.6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: kGold.withValues(alpha: 0.5)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onVorgabe,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Neue Karten', maxLines: 1, style: TextStyle(fontSize: 10, color: kDim)),
                // "Chinesisch (vereinfacht) · NM" soll auch noch ganz zu lesen sein
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(kurz.isEmpty ? 'Sprache, Zustand' : kurz,
                      style: TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w600, color: kurz.isEmpty ? Colors.white : kGold)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _foilSchalter() {
    final an = widget.foilAn, name = widget.spiel.foilName!;
    return Tooltip(
      message: an ? 'Neue Karten werden als $name aufgenommen' : 'Neue Karten als $name aufnehmen',
      child: GestureDetector(
        onTap: () => widget.onFoil!(!an),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            color: an ? kGold : Colors.black.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: kGold.withValues(alpha: 0.5)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.auto_awesome, size: 14, color: an ? const Color(0xFF241A00) : kGold),
              const SizedBox(width: 5),
              Text(name.split(' ').first,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: an ? const Color(0xFF241A00) : Colors.white,
                  )),
            ],
          ),
        ),
      ),
    );
  }

  Widget _flashPill() => Positioned(
        top: MediaQuery.of(context).padding.top + 64,
        left: 16,
        right: 16,
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(color: kOk, borderRadius: BorderRadius.circular(30)),
            child: Text('✓ $_flash',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFF06240F), fontWeight: FontWeight.bold)),
          ),
        ),
      );

  Widget _hintPill() => Positioned(
        top: MediaQuery.of(context).padding.top + 64,
        left: 24,
        right: 24,
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.82),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: kGold, width: 1),
            ),
            child: Text(_hint!,
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: kGold)),
          ),
        ),
      );

  Widget _diagnostics() {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 64,
      left: 12,
      right: 12,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF3A3F47)),
        ),
        child: DefaultTextStyle(
          style: const TextStyle(fontSize: 11, color: Color(0xFFD7DBE0), height: 1.45),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('DIAGNOSE  (lange auf die Kopfzeile tippen zum Ausblenden)',
                  style: TextStyle(fontSize: 10, color: kGold, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text('Bilder: $_framesSeen · ausgewertet: $_framesAnalyzed · Fehler: $_framesFailed'
                  ' · zuletzt $_dauer ms'),
              Text('Bild: $_imageInfo'),
              Text('Bestätigung: ${_diagPruefung()}'),
              if (widget.spiel.istOnePiece) Text('Bild-Fingerabdruck: $_artworkInfo'),
              const SizedBox(height: 4),
              Text('Gelesener Text: ${_lastOcr.isEmpty ? '(noch keiner)' : _lastOcr}',
                  maxLines: 4, overflow: TextOverflow.ellipsis),
              if (_lastError != null) ...[
                const SizedBox(height: 4),
                Text('Fehler: $_lastError',
                    maxLines: 6, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFFFF8A8A))),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _diagPruefung() {
    final p = _ablauf.pruefling(DateTime.now());
    return p == null ? '-' : '${p.treffer.card.id} (${p.anzahl} von ${p.noetig}, ${p.treffer.punkte} Punkte)';
  }

  ({String text, IconData icon}) _status() {
    if (!_scanning) return (text: 'Pausiert', icon: Icons.pause_circle_outline);
    final jetzt = DateTime.now();
    final p = _ablauf.pruefling(jetzt)?.treffer;
    if (p != null) {
      return (
        text: p.sicher ? 'Prüfe ${p.card.id} …' : '${p.card.name}: suche die Ausgabe …',
        icon: Icons.hourglass_top,
      );
    }
    if (_ablauf.liegtNoch(jetzt)) return (text: 'Schon drin – noch eine? Auf + tippen', icon: Icons.check_circle_outline);
    return (text: 'Scannt automatisch', icon: Icons.sensors);
  }

  Widget _controls() {
    final status = _status();
    _statusText = status.text;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 26,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.leiste != null) ...[widget.leiste!, const SizedBox(height: 10)],
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(status.icon, size: 16, color: _scanning ? kGold : kDim),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      status.text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: widget.onVorgabe == null ? null : _vorgabeKnopf(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: () => setState(() {
                      _scanning = !_scanning;
                      _ablauf.verwerfen();
                    }),
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white24, width: 4),
                      ),
                      child: Icon(_scanning ? Icons.pause : Icons.play_arrow, color: kAccent, size: 28),
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Gegengewicht, damit der Pausenknopf in der Mitte bleibt
                  const Expanded(child: SizedBox()),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuideOverlay extends StatelessWidget {
  final List<Rect> felder;

  const _GuideOverlay({required this.felder});

  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: CustomPaint(size: Size.infinite, painter: _GuidePainter(felder)));
}

class _GuidePainter extends CustomPainter {
  /// Wo Nummer und Name stehen, als Anteile der Karte ([Spiel.scanFelder]).
  final List<Rect> felder;

  const _GuidePainter(this.felder);

  @override
  void paint(Canvas canvas, Size size) {
    final frameWidth = size.width * kFrameWidthFraction;
    final frameHeight = frameWidth * (88 / 63);
    final left = (size.width - frameWidth) / 2;
    final top = (size.height - frameHeight) / 2 + size.height * kFrameVerticalShift;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, top, frameWidth, frameHeight),
      const Radius.circular(14),
    );

    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height)),
        Path()..addRRect(rect),
      ),
      Paint()..color = const Color(0x8C000000),
    );

    final corner = Paint()
      ..color = kGold
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    const len = 28.0;
    final r = rect.outerRect;
    canvas.drawLine(Offset(r.left, r.top + len), Offset(r.left, r.top), corner);
    canvas.drawLine(Offset(r.left, r.top), Offset(r.left + len, r.top), corner);
    canvas.drawLine(Offset(r.right - len, r.top), Offset(r.right, r.top), corner);
    canvas.drawLine(Offset(r.right, r.top), Offset(r.right, r.top + len), corner);
    canvas.drawLine(Offset(r.left, r.bottom - len), Offset(r.left, r.bottom), corner);
    canvas.drawLine(Offset(r.left, r.bottom), Offset(r.left + len, r.bottom), corner);
    canvas.drawLine(Offset(r.right - len, r.bottom), Offset(r.right, r.bottom), corner);
    canvas.drawLine(Offset(r.right, r.bottom), Offset(r.right, r.bottom - len), corner);

    // Wo Kartennummer und Name sitzen - dort muss es scharf sein
    final feld = Paint()
      ..color = const Color(0x66FFB703)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    for (final f in felder) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(r.left + frameWidth * f.left, r.top + frameHeight * f.top, frameWidth * f.width,
              frameHeight * f.height),
          const Radius.circular(4),
        ),
        feld,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GuidePainter alt) => alt.felder != felder;
}
