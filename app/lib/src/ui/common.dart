import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../models.dart';
import '../strings.dart';
import 'event_detail.dart';

/// Gives every screen access to [AppState] and rebuilds it on changes.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

/// Opens [uri] in the system browser or the app that handles it. Links never
/// open inside this app, so a page cannot read or imitate it.
Future<void> openLink(BuildContext context, Uri uri) async {
  final messenger = ScaffoldMessenger.of(context);
  final failed = S.of(context).linkFailed;
  var opened = false;
  if (uri.scheme == 'https') {
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on PlatformException {
      opened = false;
    }
  }
  if (!opened) messenger.showSnackBar(SnackBar(content: Text(failed)));
}

final _emailAddress = RegExp(r"^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$");

/// [address] when it is a plain email address, otherwise null.
String? validProposalEmail(String address) => _emailAddress.hasMatch(address) ? address : null;

/// The `mailto:` link behind "Propose an event". Nothing is sent by the app:
/// the person reviews and sends the message from their own email app.
Uri proposalUri(String address, S s) => Uri(
  scheme: 'mailto',
  path: address,
  query:
      'subject=${Uri.encodeComponent(s.proposalSubject)}'
      '&body=${Uri.encodeComponent(s.proposalBody)}',
);

/// The same message as plain text, for people who use webmail: a `mailto:`
/// link does nothing on a computer that has no email program set up.
String proposalText(String address, S s) =>
    '${s.proposalTo}: $address\n${s.proposalSubjectLabel}: ${s.proposalSubject}\n\n${s.proposalBody}';

/// Explains how to propose an event and offers two ways to write the message:
/// the email app, or a copy of the text to paste into any email.
Future<void> proposeEvent(BuildContext context, String address) {
  final s = S.of(context);
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(s.proposeEvent),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text(s.proposalHelp), const SizedBox(height: 12), SelectableText(address)],
      ),
      actions: [
        TextButton(
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            await Clipboard.setData(ClipboardData(text: proposalText(address, s)));
            messenger.showSnackBar(SnackBar(content: Text(s.proposalCopied)));
          },
          child: Text(s.copyText),
        ),
        FilledButton(
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            var opened = false;
            try {
              opened = await launchUrl(
                proposalUri(address, s),
                mode: LaunchMode.externalApplication,
              );
            } on PlatformException {
              opened = false;
            }
            if (!opened) messenger.showSnackBar(SnackBar(content: Text(s.noEmailApp)));
          },
          child: Text(s.openEmailApp),
        ),
      ],
    ),
  );
}

/// An event image from the verified cache, or a neutral placeholder while it
/// loads, when it is missing, or when its hash does not match the feed.
///
/// The whole picture is shown, never a crop: most event pictures are logos or
/// posters. The space around it is white because the feed flattens transparent
/// pictures onto white.
class EventPicture extends StatelessWidget {
  const EventPicture({super.key, required this.file, this.alt, this.decodeWidth});

  final ImageFile? file;
  final String? alt;

  /// Decode at this width (in physical pixels) to save memory in lists.
  final int? decodeWidth;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final placeholder = ColoredBox(
      color: colors.secondaryContainer,
      child: Center(
        child: ExcludeSemantics(
          child: Icon(Icons.event, color: colors.onSecondaryContainer.withValues(alpha: 0.5)),
        ),
      ),
    );
    final file = this.file;
    if (file == null) return placeholder;
    return FutureBuilder(
      future: AppScope.of(context).repository.image(file),
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null) return placeholder;
        return ColoredBox(
          color: Colors.white,
          child: Image.memory(
            bytes,
            fit: BoxFit.contain,
            width: double.infinity,
            height: double.infinity,
            cacheWidth: decodeWidth,
            gaplessPlayback: true,
            semanticLabel: alt,
            excludeFromSemantics: alt == null,
            errorBuilder: (_, _, _) => placeholder,
          ),
        );
      },
    );
  }
}

class FavouriteButton extends StatelessWidget {
  const FavouriteButton({super.key, required this.event});

  final Event event;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S.of(context);
    final saved = state.isFavourite(event);
    return IconButton(
      isSelected: saved,
      tooltip: saved ? s.saved : s.save,
      icon: const Icon(Icons.star_border),
      selectedIcon: const Icon(Icons.star),
      onPressed: () => state.toggleFavourite(event),
    );
  }
}

class EventTile extends StatelessWidget {
  const EventTile({super.key, required this.event});

  final Event event;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final taxonomies = AppScope.of(context).feed!.taxonomies;
    final theme = Theme.of(context);
    final place = event.venue?.city ?? s.online;
    final status = switch (event.status) {
      'cancelled' => s.cancelled,
      'postponed' => s.postponed,
      _ => null,
    };
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () =>
            Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => EventDetailPage(eventId: event.id))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 0, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox.square(
                  dimension: 76,
                  // Decorative in the list: the title next to it says the same.
                  child: EventPicture(file: event.image?.thumb, decodeWidth: 256),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.title.of(s.lang),
                      style: theme.textTheme.titleMedium?.copyWith(
                        decoration: event.cancelled ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (status != null) status.toUpperCase(),
                        '${s.when(event)} · $place',
                        taxonomies.label('type', event.type, s.lang),
                      ].join('\n'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              FavouriteButton(event: event),
            ],
          ),
        ),
      ),
    );
  }
}

class EmptyMessage extends StatelessWidget {
  const EmptyMessage(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );
}
