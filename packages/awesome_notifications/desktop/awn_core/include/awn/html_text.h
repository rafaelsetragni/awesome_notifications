#pragma once

#include <string>

#include "awn/export.h"

namespace awn {

/// The notification texts (title, body, summary, button labels) are HTML, as
/// on Android. Where a surface can't format text inline, the tags are removed;
/// where it knows a few, those are kept. Pure, so it is unit-tested everywhere.
class AWN_API HtmlText {
 public:
  /// Removes every tag (<br> and </p> become line breaks) and decodes the
  /// basic entities: for surfaces without inline formatting (Windows toasts,
  /// freedesktop servers without "body-markup").
  static std::string plain(const std::string& html);
  /// Keeps <b>, <i> and <u>, escaping everything else: for freedesktop servers
  /// with "body-markup".
  static std::string basicMarkup(const std::string& html);
};

}  // namespace awn
