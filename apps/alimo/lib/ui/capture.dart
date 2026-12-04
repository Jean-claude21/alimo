import 'dart:async';
import 'dart:typed_data';

import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo/ui/ocr.dart';
import 'package:alimo/ui/privacy.dart';
import 'package:alimo/ui/product.dart';
import 'package:alimo/ui/scan.dart';
import 'package:alimo_capture/alimo_capture.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Planches 02, 03 et 11.2 · Ajouter des courses.
/// Chaque mode produit des lignes à vérifier ; rien n'entre en cuisine sans
/// la confirmation « Ajouter N articles à ma cuisine ».
class CaptureView extends StatefulWidget {
  const new({this.initial = const [], this.mode, super.key});
  final List<LotDraft> initial;
  final CaptureMode? mode;

  @override
  State<CaptureView> createState() => _CaptureViewState();
}

class _Marker {
  new(this.x, this.y);
  final double x;
  final double y;
}

class _CaptureViewState extends State<CaptureView> {
  late CaptureMode mode =
      widget.mode ??
      (widget.initial.isEmpty ? CaptureMode.photo : CaptureMode.manual);
  late List<LotDraft> drafts = [...widget.initial];
  final text = TextEditingController();
  final code = TextEditingController();
  Uint8List? photo;
  String? videoName;
  final markers = <_Marker>[];
  String? message;
  bool busy = false;
  final speech = SpeechToText();
  bool listening = false;

  @override
  void dispose() {
    unawaited(speech.cancel());
    text.dispose();
    code.dispose();
    super.dispose();
  }

  /// Dictée par la reconnaissance vocale du téléphone ou du navigateur.
  Future<void> _dictate() async {
    if (listening) {
      await speech.stop();
      return;
    }
    final ok = await speech.initialize(
      onStatus: (s) {
        if (!mounted) return;
        if (s == 'done' || s == 'notListening') {
          setState(() => listening = false);
        }
      },
      onError: (_) {
        if (mounted) setState(() => listening = false);
      },
    );
    if (!mounted) return;
    if (!ok) {
      setState(
        () => message = 'La dictée n’est pas disponible ici. Utilise la dictée de ton clavier.',
      );
      return;
    }
    final before = text.text.trim();
    setState(() {
      listening = true;
      message = null;
    });
    await speech.listen(
      onResult: (r) {
        if (!mounted) return;
        final heard = r.finalResult
            ? speechLines(r.recognizedWords)
            : r.recognizedWords;
        setState(
          () =>
              text.text = [before, heard].where((s) => s.isNotEmpty).join('\n'),
        );
      },
      listenOptions: SpeechListenOptions(
        localeId: 'fr_FR',
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 3),
      ),
    );
  }

  /// Photo du ticket, lue sur le téléphone (ML Kit), lignes à relire.
  Future<void> _scanTicket() async {
    final file = await ImagePicker().pickImage(source: ImageSource.camera);
    if (file == null || !mounted) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final lines = ticketLines(await recognizeText(file.path));
      if (!mounted) return;
      setState(() {
        busy = false;
        if (lines.isEmpty) {
          message = 'Aucun article lu. Reprends la photo bien à plat, ou recopie les lignes.';
        } else {
          text.text = lines;
        }
      });
    } on Object {
      if (mounted) {
        setState(() {
          busy = false;
          message = 'Lecture du ticket impossible. Recopie les lignes.';
        });
      }
    }
  }

  String get _subtitle => switch (mode) {
    CaptureMode.video =>
      'Filme tes courses, puis place un repère sur chaque article à ajouter.',
    CaptureMode.photo => 'Prends tes courses en photo, puis touche chaque article pour le repérer.',
    CaptureMode.barcode =>
      'Scanne le code-barres avec la caméra, ou tape ses chiffres.',
    CaptureMode.ticket =>
      ticketOcrAvailable
          ? 'Photographie ton ticket : les articles sont lus sur ton téléphone, à relire avant d’ajouter.'
          : 'Recopie ou colle les lignes de ton ticket. Les lignes sont à vérifier.',
    CaptureMode.voice => 'Dis ce que tu as rapporté, par exemple « deux tomates et un litre de lait », puis relis.',
    CaptureMode.manual =>
      widget.initial.isEmpty ? 'Indique ce que tu as et où tu le ranges.' : 'Achats préremplis. Vérifie les quantités et le rangement avant de les ajouter.',
  };

  Future<void> _pickPhoto(ImageSource source) async {
    final file = await ImagePicker().pickImage(source: source, maxWidth: 1600);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() {
      photo = bytes;
      markers.clear();
      message = 'Touche chaque article sur la photo pour le repérer.';
    });
  }

  Future<void> _pickVideo(ImageSource source) async {
    final file = await ImagePicker().pickVideo(
      source: source,
      maxDuration: const Duration(seconds: 30),
    );
    if (file == null) return;
    setState(() {
      videoName = file.name;
      message =
          'Vidéo enregistrée. Ajoute un repère par article vu dans la vidéo.';
    });
  }

  Future<void> _addMarker(Offset local, Size size) async {
    final marker = _Marker(local.dx / size.width, local.dy / size.height);
    setState(() => markers.add(marker));
    final d = await showLotForm(context, title: 'Repère ${markers.length}');
    if (!mounted) return;
    if (d == null) {
      setState(() => markers.remove(marker));
    } else {
      setState(() => drafts.add(d));
    }
  }

  Future<void> _addManual() async {
    final d = await showLotForm(context, title: 'Ajouter un aliment');
    if (d != null) setState(() => drafts.add(d));
  }

  Future<void> _scan() async {
    final c = await push<String>(context, const ScanView());
    if (c == null || !mounted) return;
    code.text = c;
    await _lookup();
  }

  Future<void> _lookup() async {
    final scope = AppScope.of(context);
    final c = code.text.replaceAll(RegExp(r'\D'), '');
    if (c.length < 8) {
      setState(() => message = 'Un code-barres compte au moins 8 chiffres.');
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final p = await scope.catalog.byGtin(c);
      if (!mounted) return;
      setState(() => busy = false);
      if (p == null) {
        setState(
          () => message = 'Produit introuvable dans Open Food Facts. Tu peux l’ajouter à la main.',
        );
        return;
      }
      await push<void>(context, ProductView(product: p));
    } on Object {
      if (mounted) {
        setState(() {
          busy = false;
          message =
              'Recherche impossible pour l’instant. Vérifie ta connexion.';
        });
      }
    }
  }

  /// Rangement conseillé par le registre de conservation quand l'aliment y
  /// est reconnu (tomates hors du frigo, viande au froid…) ; la personne
  /// corrige à la revue.
  List<LotDraft> _ranged(List<LotDraft> lines) {
    final guide = AppScope.of(context).action.guide;
    return [
      for (final d in lines)
        switch (guide?.match(d.name)) {
          final c? => d.copyWith(zone: c.zone),
          null => d,
        },
    ];
  }

  Future<void> _prepareLines() async {
    final raw = text.text.trim();
    if (raw.isEmpty) return;
    final account = AppScope.of(context).account;
    await ensureAiConsent(context);
    if (!mounted) return;
    setState(() => busy = true);
    // L'IA de l'API d'abord quand elle est là (et acceptée), sinon les
    // règles locales.
    final ai = await account.aiShoppingLines(raw);
    if (!mounted) return;
    final local = parseLines(raw);
    // Les prix du ticket restent ceux lus sur le ticket, ligne à ligne.
    final lines = (ai == null || ai.isEmpty)
        ? local
        : ai.length == local.length
        ? [
            for (final (i, d) in ai.indexed)
              d.copyWith(priceCents: local[i].priceCents),
          ]
        : ai;
    setState(() {
      busy = false;
      drafts.addAll(_ranged(lines));
      message = lines.isEmpty
          ? 'Aucune ligne reconnue.'
          : ai != null && ai.isNotEmpty
          ? 'Lignes proposées par l’IA. Relis noms, quantités et rangement avant d’ajouter.'
          : 'Lignes préparées. Corrige les quantités avant d’ajouter.';
      text.clear();
    });
  }

  Future<void> _commit() async {
    final scope = AppScope.of(context);
    final n = await scope.action.addLots(drafts);
    // Un ticket chiffré devient un achat : budget, suivi des prix, et prix
    // de la zone si la personne les partage (spec 018).
    if (mode == CaptureMode.ticket) {
      if (await scope.action.recordTicket(drafts) case final p?) {
        unawaited(scope.account.contributePurchase(p));
      }
    }
    if (!mounted) return;
    toast(
      context,
      n > 1
          ? '$n articles ajoutés à ta cuisine'
          : '1 article ajouté à ta cuisine',
    );
    goTab(context, 1);
  }

  @override
  Widget build(BuildContext context) {
    final selected = drafts.where((d) => d.selected).length;
    return AlimoScreen(
      header: 'Capture',
      title: 'Ajouter des courses',
      subtitle: _subtitle,
      actions: [
        PrimaryButton(
          selected == 0
              ? 'Confirmer les articles sélectionnés'
              : 'Ajouter $selected article${selected > 1 ? 's' : ''} à ma cuisine',
          onPressed: selected == 0 ? null : _commit,
        ),
      ],
      children: [
        ChoiceChips<CaptureMode>(
          values: CaptureMode.values,
          selected: mode,
          label: (m) => m.label,
          onChanged: (m) => setState(() {
            mode = m;
            message = null;
          }),
        ),
        ..._modeBody(),
        if (message != null) Note(message!),
        if (drafts.isNotEmpty) ...[
          GroupTitle(
            'Vérifier ${drafts.length} article${drafts.length > 1 ? 's' : ''}',
          ),
          RowList(
            children: [
              for (final (i, d) in drafts.indexed)
                AlimoRow(
                  leading: Checkbox(
                    value: d.selected,
                    onChanged: (v) =>
                        setState(() => drafts[i] = d.copyWith(selected: v)),
                  ),
                  title: '${i + 1}. ${d.name}',
                  subtitle:
                      '${fmtQty(d.quantity, d.unit)} · ${d.zone.label}'
                      '${d.expiry == null ? '' : ' · ${d.dateKind.label} ${fmtDate(d.expiry)}'}',
                  trailing: TextButton(
                    onPressed: () async {
                      final edited = await showLotForm(
                        context,
                        title: 'Modifier l’article',
                        initial: d,
                      );
                      if (edited != null) setState(() => drafts[i] = edited);
                    },
                    child: Text(
                      'Modifier',
                      style: AlimoText.label.copyWith(fontSize: 11),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  List<Widget> _modeBody() {
    switch (mode) {
      case CaptureMode.photo:
        return [
          _media(),
          ActionPair(
            OutlineAction(
              'Ouvrir la caméra',
              onPressed: () => _pickPhoto(ImageSource.camera),
            ),
            OutlineAction(
              'Importer une photo',
              onPressed: () => _pickPhoto(ImageSource.gallery),
            ),
          ),
          const SizedBox(height: 6),
          OutlineAction(
            'Ajouter un article sans repère',
            onPressed: _addManual,
          ),
        ];
      case CaptureMode.video:
        return [
          _videoBox(),
          ActionPair(
            OutlineAction(
              'Filmer',
              onPressed: () => _pickVideo(ImageSource.camera),
            ),
            OutlineAction(
              'Importer une vidéo',
              onPressed: () => _pickVideo(ImageSource.gallery),
            ),
          ),
          const SizedBox(height: 6),
          OutlineAction(
            'Ajouter un repère',
            onPressed: videoName == null ? null : _addManual,
          ),
        ];
      case CaptureMode.barcode:
        return [
          PrimaryButton(
            'Scanner avec la caméra',
            icon: Icons.qr_code_scanner,
            onPressed: busy ? null : _scan,
          ),
          const SizedBox(height: 10),
          FieldLabel(
            'Code-barres',
            TextField(
              controller: code,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(hintText: '3017620422003'),
              onSubmitted: (_) => _lookup(),
            ),
          ),
          OutlineAction(
            busy ? 'Recherche…' : 'Vérifier ce code',
            onPressed: busy ? null : _lookup,
          ),
          const SizedBox(height: 6),
          Text(
            'Fiches issues d’Open Food Facts (licence ODbL).',
            style: AlimoText.small,
          ),
        ];
      case CaptureMode.ticket || CaptureMode.voice:
        final ticket = mode == CaptureMode.ticket;
        return [
          if (ticket && ticketOcrAvailable)
            PrimaryButton(
              busy ? 'Lecture du ticket…' : 'Photographier le ticket',
              icon: Icons.receipt_long_outlined,
              onPressed: busy ? null : _scanTicket,
            ),
          if (!ticket)
            PrimaryButton(
              listening ? 'J’écoute… toucher pour finir' : 'Dicter',
              icon: listening ? Icons.stop_circle_outlined : Icons.mic_none,
              onPressed: _dictate,
            ),
          const SizedBox(height: 9),
          ActionPair(
            OutlineAction('Ajouter un aliment', onPressed: _addManual),
            OutlineAction(
              'Essayer avec un exemple',
              onPressed: () => setState(
                () => text.text = ticket ? kExampleTicket : kExampleVoice,
              ),
            ),
          ),
          const SizedBox(height: 9),
          FieldLabel(
            ticket
                ? 'Articles du ticket, un par ligne'
                : 'Transcription à relire',
            TextField(controller: text, minLines: 3, maxLines: 6),
          ),
          OutlineAction(
            busy ? 'Préparation…' : 'Préparer les lignes',
            onPressed: busy ? null : _prepareLines,
          ),
        ];
      case CaptureMode.manual:
        return [
          ActionPair(
            OutlineAction('Ajouter un aliment', onPressed: _addManual),
            OutlineAction(
              'Essayer avec un exemple',
              onPressed: () => setState(
                () => drafts.addAll(_ranged(parseLines(kExampleTicket))),
              ),
            ),
          ),
        ];
    }
  }

  Widget _media() {
    if (photo == null) {
      return Container(
        height: 135,
        margin: const EdgeInsets.only(bottom: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFE9F0E5),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.center_focus_weak,
              size: 29,
              color: Color(0xFF365B48),
            ),
            const SizedBox(height: 5),
            Text(
              'Place ton média ici',
              style: AlimoText.label.copyWith(color: const Color(0xFF365B48)),
            ),
          ],
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(13)),
      child: LayoutBuilder(
        builder: (context, c) => GestureDetector(
          onTapUp: (t) {
            final box = context.findRenderObject()! as RenderBox;
            unawaited(_addMarker(t.localPosition, box.size));
          },
          child: Stack(
            children: [
              Image.memory(photo!, width: c.maxWidth, fit: BoxFit.fitWidth),
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (context, box) => Stack(
                    children: [
                      for (final (i, m) in markers.indexed)
                        Positioned(
                          left: m.x * box.maxWidth - 16,
                          top: m.y * box.maxHeight - 16,
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: AlimoColors.marker,
                                width: 2,
                              ),
                              borderRadius: BorderRadius.circular(7),
                              boxShadow: const [
                                BoxShadow(
                                  color: AlimoColors.forest,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                            alignment: Alignment.topLeft,
                            child: Container(
                              height: 18,
                              constraints: const BoxConstraints(minWidth: 18),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: AlimoColors.forest,
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                '${i + 1}',
                                style: AlimoText.label.copyWith(
                                  color: Colors.white,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _videoBox() => Container(
    height: 135,
    margin: const EdgeInsets.only(bottom: 6),
    decoration: BoxDecoration(
      color: const Color(0xFFE9F0E5),
      borderRadius: BorderRadius.circular(13),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          videoName == null
              ? Icons.videocam_outlined
              : Icons.check_circle_outline,
          size: 29,
          color: const Color(0xFF365B48),
        ),
        const SizedBox(height: 5),
        Text(
          videoName ?? 'Place ton média ici',
          style: AlimoText.label.copyWith(color: const Color(0xFF365B48)),
        ),
      ],
    ),
  );
}
