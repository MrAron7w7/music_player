import 'package:material_ui/material_ui.dart';

class SearchBarWidget extends StatefulWidget {
  const SearchBarWidget({
    super.key,
    required this.controller,
    required this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.focusNode,
    this.autofocus = false,
    this.hintText = 'Canciones, artistas o álbumes',
    this.trailing,
    this.onVoiceSearch,
    this.isListening = false,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final FocusNode? focusNode;
  final bool autofocus;
  final String hintText;
  final Widget? trailing;
  final VoidCallback? onVoiceSearch;
  final bool isListening;

  @override
  State<SearchBarWidget> createState() => _SearchBarWidgetState();
}

class _SearchBarWidgetState extends State<SearchBarWidget> {
  FocusNode? _ownedFocusNode;
  FocusNode get _focusNode =>
      widget.focusNode ?? (_ownedFocusNode ??= FocusNode());

  @override
  void dispose() {
    _ownedFocusNode?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fixedActions = <Widget>[
      if (widget.onVoiceSearch != null)
        _VoiceSearchButton(
          listening: widget.isListening,
          onPressed: widget.onVoiceSearch!,
        ),
      if (widget.trailing != null) widget.trailing!,
    ];
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: 54,
        child: TextField(
          controller: widget.controller,
          focusNode: _focusNode,
          autofocus: widget.autofocus,
          onChanged: widget.onChanged,
          onSubmitted: widget.onSubmitted,
          onTap: widget.onTap,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: widget.hintText,
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: ValueListenableBuilder<TextEditingValue>(
              valueListenable: widget.controller,
              builder: (context, value, _) {
                final actions = <Widget>[
                  ...fixedActions,
                  if (value.text.isNotEmpty)
                    IconButton(
                      tooltip: 'Limpiar búsqueda',
                      onPressed: () {
                        widget.controller.clear();
                        widget.onChanged('');
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
                ];
                if (actions.isEmpty) return const SizedBox.shrink();
                return Row(mainAxisSize: MainAxisSize.min, children: actions);
              },
            ),
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ),
    );
  }
}

class _VoiceSearchButton extends StatelessWidget {
  const _VoiceSearchButton({required this.listening, required this.onPressed});

  final bool listening;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: listening ? 'Detener dictado' : 'Buscar por voz',
      onPressed: onPressed,
      icon: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: listening
              ? colors.primary.withValues(alpha: .2)
              : Colors.transparent,
        ),
        child: Icon(
          listening ? Icons.mic_rounded : Icons.mic_none_rounded,
          color: listening ? colors.primary : null,
        ),
      ),
    );
  }
}
