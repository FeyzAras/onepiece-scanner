import 'package:flutter/material.dart';

import 'widgets.dart';

/// Bausteine fuer Filterzeilen und Auswahl-Blaetter, gleich in allen Ranglisten.

/// Knopf in einer Filterzeile: grau, solange nichts eingestellt ist, sonst golden.
class FilterKnopf extends StatelessWidget {
  final IconData icon;
  final String text;
  final bool aktiv;
  final VoidCallback onTap;
  final String tooltip;
  final VoidCallback? onLoeschen;

  const FilterKnopf(
    this.icon,
    this.text, {
    super.key,
    required this.aktiv,
    required this.onTap,
    required this.tooltip,
    this.onLoeschen,
  });

  @override
  Widget build(BuildContext context) {
    final vorne = aktiv ? const Color(0xFF241A00) : kDim;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Tooltip(
        message: tooltip,
        child: InputChip(
          avatar: Icon(icon, size: 15, color: vorne),
          label: Text(text, style: TextStyle(fontSize: 12, color: vorne)),
          selected: aktiv,
          showCheckmark: false,
          selectedColor: kGold,
          backgroundColor: kRow,
          side: BorderSide.none,
          // Eng gesetzt, damit alle Knoepfe auch bei 360 dp in eine Zeile passen
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          labelPadding: const EdgeInsets.only(left: 3, right: 4),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          onPressed: onTap,
          onDeleted: onLoeschen,
          deleteIcon: Icon(Icons.close, size: 14, color: vorne),
        ),
      ),
    );
  }
}

/// Blatt von unten mit Titel und Zeilen zur Auswahl.
Future<T?> zeigeWahlBlatt<T>(BuildContext context, String titel, List<Widget> Function(BuildContext ctx) inhalt) =>
    showModalBottomSheet<T>(
      context: context,
      backgroundColor: kSurface,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(top: 16, bottom: 10),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                child: Text(titel, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
              ...inhalt(ctx),
            ],
          ),
        ),
      ),
    );

/// Eine Zeile in [zeigeWahlBlatt].
class WahlZeile extends StatelessWidget {
  final String titel;
  final String? unten;
  final bool gewaehlt;
  final VoidCallback onTap;
  final Widget? vorne;
  final Widget? hinten;

  const WahlZeile({
    super.key,
    required this.titel,
    this.unten,
    this.gewaehlt = false,
    required this.onTap,
    this.vorne,
    this.hinten,
  });

  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        leading: vorne ??
            Icon(gewaehlt ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                size: 20, color: gewaehlt ? kGold : kDim),
        title: Text(titel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: gewaehlt ? kGold : Colors.white)),
        subtitle: unten == null ? null : Text(unten!, style: const TextStyle(fontSize: 11.5, color: kDim)),
        trailing: hinten,
        onTap: onTap,
      );
}

/// Eine Seite, die im Browser aufgeht.
class LinkZeile extends StatelessWidget {
  final String name;
  final String was;
  final VoidCallback onTap;

  const LinkZeile({super.key, required this.name, required this.was, required this.onTap});

  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        leading: const Icon(Icons.open_in_new, size: 19, color: kDim),
        title: Text(name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        subtitle: Text(was, style: const TextStyle(fontSize: 11.5, color: kDim)),
        onTap: onTap,
      );
}

/// Umschalter in einem Filter-Blatt.
class FilterWahl extends StatelessWidget {
  final String text;
  final bool an;
  final VoidCallback onTap;

  const FilterWahl(this.text, {super.key, required this.an, required this.onTap});

  @override
  Widget build(BuildContext context) => FilterChip(
        label: Text(text, style: const TextStyle(fontSize: 12)),
        selected: an,
        showCheckmark: false,
        selectedColor: kGold,
        backgroundColor: kRow,
        side: BorderSide.none,
        labelStyle: TextStyle(color: an ? const Color(0xFF241A00) : kDim),
        onSelected: (_) => onTap(),
      );
}

/// Suchfeld mit Lupe und Kreuz zum Leeren.
class SuchFeld extends StatelessWidget {
  final TextEditingController controller;
  final String hinweis;
  final ValueChanged<String> onChanged;
  final bool autofocus;

  const SuchFeld({
    super.key,
    required this.controller,
    required this.hinweis,
    required this.onChanged,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) => TextField(
          controller: controller,
          autofocus: autofocus,
          onChanged: onChanged,
          style: const TextStyle(fontSize: 14),
          decoration: InputDecoration(
            hintText: hinweis,
            hintStyle: const TextStyle(color: kDim, fontSize: 14),
            prefixIcon: const Icon(Icons.search, size: 19, color: kDim),
            suffixIcon: controller.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Suche leeren',
                    icon: const Icon(Icons.close, size: 18, color: kDim),
                    onPressed: () {
                      controller.clear();
                      onChanged('');
                    },
                  ),
            filled: true,
            fillColor: kRow,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
      );
}
