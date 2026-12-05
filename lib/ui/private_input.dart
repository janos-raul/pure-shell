// PureShell - an open-source Android SSH client
// Copyright (C) 2026 Janos-Raul
// SPDX-License-Identifier: GPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify it
// under the terms of the GNU General Public License as published by the Free
// Software Foundation, either version 3 of the License, or (at your option)
// any later version. See the LICENSE file for details.

import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

/// Text fields that ask the keyboard not to learn from, store or "fix" what is
/// typed: no personalized learning (IME_FLAG_NO_PERSONALIZED_LEARNING on
/// Android), no suggestions, no autocorrect, no smart dashes or quotes.
///
/// This is a request to the keyboard app; third-party keyboards may ignore it.
class PrivateTextFormField extends StatelessWidget {
  const PrivateTextFormField({
    super.key,
    this.controller,
    this.decoration,
    this.keyboardType,
    this.validator,
    this.textInputAction,
    this.obscureText = false,
    this.autofocus = false,
    this.onFieldSubmitted,
    this.style,
    this.minLines,
    this.maxLines = 1,
    this.focusNode,
    this.onChanged,
    this.onEditingComplete,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;

  /// Replaces the default end of editing, which drops the focus (and the
  /// keyboard) on Enter.
  final VoidCallback? onEditingComplete;
  final InputDecoration? decoration;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final bool autofocus;
  final ValueChanged<String>? onFieldSubmitted;
  final TextStyle? style;

  /// More than one line for text such as snippets (null [maxLines] grows).
  final int? minLines;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      onEditingComplete: onEditingComplete,
      decoration: decoration,
      style: style,
      keyboardType: keyboardType,
      validator: validator,
      textInputAction: textInputAction,
      obscureText: obscureText,
      minLines: minLines,
      maxLines: obscureText ? 1 : maxLines,
      autofocus: autofocus,
      onFieldSubmitted: onFieldSubmitted,
      autocorrect: false,
      enableSuggestions: false,
      enableIMEPersonalizedLearning: false,
      smartDashesType: SmartDashesType.disabled,
      smartQuotesType: SmartQuotesType.disabled,
    );
  }
}

/// The terminal view with the keyboard settings pinned in our code.
///
/// xterm 4.0.0 itself sends `autocorrect: false`, `enableSuggestions: false`
/// and `enableIMEPersonalizedLearning: false` to the keyboard (it does not
/// expose them, and does not set smart dashes/quotes). We pin the keyboard
/// type explicitly (not `visiblePassword`, which some keyboards, Samsung's
/// especially, answer with a different layout) and a test checks what xterm
/// actually sends, so an xterm update cannot silently drop these flags.
class PrivateTerminalView extends StatelessWidget {
  const PrivateTerminalView(
    this.terminal, {
    super.key,
    required this.focusNode,
    required this.textStyle,
    this.theme = TerminalThemes.defaultTheme,
    this.autofocus = true,
    this.hardwareKeyboardOnly = false,
    this.controller,
    this.shortcuts,
    this.onKeyEvent,
    this.onSecondaryTapDown,
    this.viewKey,
    this.scrollController,
  });

  /// Lets the screen scroll the terminal (search jumps to a match).
  final ScrollController? scrollController;

  /// Key of the inner TerminalView, to open its text input connection.
  final GlobalKey<TerminalViewState>? viewKey;

  /// Replaces xterm's default shortcuts (null keeps them). The desktop build
  /// passes an empty map so Ctrl+A, Ctrl+V etc. reach the shell.
  final Map<ShortcutActivator, Intent>? shortcuts;

  /// Sees every key event before xterm does.
  final FocusOnKeyEventCallback? onKeyEvent;

  /// Right-click (desktop context menu).
  final void Function(TapDownDetails, CellOffset)? onSecondaryTapDown;

  final Terminal terminal;
  final FocusNode focusNode;
  final TerminalStyle textStyle;
  final TerminalTheme theme;
  final bool autofocus;

  /// Selection state; the screen reads it for Copy.
  final TerminalController? controller;

  /// Direct input: xterm opens no keyboard connection of its own (our native
  /// view owns the keyboard); hardware key events still reach the terminal.
  final bool hardwareKeyboardOnly;

  /// The keyboard type we ask for.
  static const keyboardType = TextInputType.emailAddress;

  @override
  Widget build(BuildContext context) {
    return TerminalView(
      terminal,
      key: viewKey,
      focusNode: focusNode,
      controller: controller,
      scrollController: scrollController,
      autofocus: autofocus,
      hardwareKeyboardOnly: hardwareKeyboardOnly,
      shortcuts: shortcuts,
      onKeyEvent: onKeyEvent,
      onSecondaryTapDown: onSecondaryTapDown,
      keyboardType: keyboardType,
      backgroundOpacity: 1,
      textStyle: textStyle,
      theme: theme,
    );
  }
}
