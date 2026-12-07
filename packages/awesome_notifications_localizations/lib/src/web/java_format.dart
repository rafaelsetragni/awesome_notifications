/// `%[index$][flags][width][.precision]conversion`, as java.util.Formatter.
final _specifier =
    RegExp(r'%(?:(\d+)\$)?([-#+ 0,(<]*)(\d+)?(?:\.(\d+))?([a-zA-Z%])');

/// Java's `String.format(format, argument)` for one String argument, which
/// 0.12.1 uses on Android for the loc args; null where Java throws (a second
/// placeholder, `%d`, a lone `%`…).
String? formatWithOneArgument(String format, String argument) {
  final out = StringBuffer();
  var ordinaryIndex = 0;
  var hasPrevious = false;
  var at = 0;
  while (at < format.length) {
    final percent = format.indexOf('%', at);
    if (percent < 0) {
      out.write(format.substring(at));
      break;
    }
    out.write(format.substring(at, percent));
    final match = _specifier.matchAsPrefix(format, percent);
    if (match == null) return null; // UnknownFormatConversion
    at = match.end;

    for (final number in [match[1], match[3], match[4]]) {
      if (number != null && number.length > 9) return null;
    }
    final explicitIndex = match[1] == null ? null : int.parse(match[1]!);
    final flags = match[2]!;
    final width = match[3] == null ? null : int.parse(match[3]!);
    final precision = match[4] == null ? null : int.parse(match[4]!);
    final conversion = match[5]!;

    if (flags.contains('-') && width == null) return null; // MissingFormatWidth
    String pad(String text) {
      if (precision != null && precision < text.length) {
        text = text.substring(0, precision);
      }
      if (width == null) return text;
      return flags.contains('-') ? text.padRight(width) : text.padLeft(width);
    }

    if (conversion == '%') {
      if (precision != null || flags.replaceAll('-', '').isNotEmpty) {
        return null;
      }
      out.write(pad('%'));
      continue;
    }
    if (conversion == 'n') {
      if (flags.isNotEmpty || width != null || precision != null) return null;
      out.write('\n');
      continue;
    }

    final text = switch (conversion) {
      's' => argument,
      'S' => argument.toUpperCase(),
      'b' => 'true', // any non-null, non-Boolean argument
      'B' => 'TRUE',
      'h' => _javaHashCode(argument).toRadixString(16),
      'H' => _javaHashCode(argument).toRadixString(16).toUpperCase(),
      // %d, %f, %tY… with a String: IllegalFormatConversion; other letters:
      // UnknownFormatConversion.
      _ => null,
    };
    if (text == null) return null;
    // FormatFlagsConversionMismatch
    if (flags.replaceAll(RegExp('[-<]'), '').isNotEmpty) return null;

    // The single argument: ordinary (first only), explicit "1$" or previous
    // "<".
    if (flags.contains('<')) {
      if (!hasPrevious) return null;
    } else if (explicitIndex != null) {
      if (explicitIndex != 1) return null;
    } else if (++ordinaryIndex > 1) {
      return null; // MissingFormatArgument
    }
    hasPrevious = true;
    out.write(pad(text));
  }
  return out.toString();
}

/// Java's `String.hashCode()`, as the unsigned value `%h` prints.
int _javaHashCode(String text) {
  var hash = 0;
  for (final unit in text.codeUnits) {
    hash = (hash * 31 + unit) & 0xFFFFFFFF;
  }
  return hash;
}
