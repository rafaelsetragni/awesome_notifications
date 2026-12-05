#include "awn/html_text.h"

#include <cctype>
#include <utility>

namespace awn {

namespace {

std::string decodeEntities(const std::string& text) {
  static const std::pair<const char*, char> entities[] = {
      {"&amp;", '&'}, {"&lt;", '<'}, {"&gt;", '>'}, {"&quot;", '"'}, {"&apos;", '\''},
      {"&#39;", '\''}, {"&nbsp;", ' '}};
  std::string out;
  for (size_t i = 0; i < text.size();) {
    bool replaced = false;
    if (text[i] == '&') {
      for (const auto& [name, c] : entities) {
        size_t n = std::char_traits<char>::length(name);
        if (text.compare(i, n, name) == 0) {
          out += c;
          i += n;
          replaced = true;
          break;
        }
      }
    }
    if (!replaced) out += text[i++];
  }
  return out;
}

std::string escapeMarkup(const std::string& text) {
  std::string out;
  for (char c : text) {
    switch (c) {
      case '&': out += "&amp;"; break;
      case '<': out += "&lt;"; break;
      case '>': out += "&gt;"; break;
      default: out += c;
    }
  }
  return out;
}

std::string lower(std::string text) {
  for (auto& c : text) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  return text;
}

/// A tag's lowercase name ("b", "/b", "br") from the text between < and >.
std::string tagName(const std::string& inner) {
  size_t end = 0;
  while (end < inner.size() && !std::isspace(static_cast<unsigned char>(inner[end])) &&
         inner[end] != '/')
    ++end;
  if (!inner.empty() && inner[0] == '/') {
    size_t close = 1;
    while (close < inner.size() && std::isalnum(static_cast<unsigned char>(inner[close]))) ++close;
    return lower(inner.substr(0, close));
  }
  return lower(inner.substr(0, end));
}

/// A '<' opens a tag only when a name (or '/' / '!') follows; else it is text.
bool opensTag(const std::string& text, size_t i) {
  if (text[i] != '<' || i + 1 >= text.size()) return false;
  unsigned char next = static_cast<unsigned char>(text[i + 1]);
  return std::isalpha(next) || next == '/' || next == '!';
}

}  // namespace

std::string HtmlText::plain(const std::string& html) {
  std::string out;
  for (size_t i = 0; i < html.size(); ++i) {
    if (opensTag(html, i)) {
      size_t close = html.find('>', i);
      if (close == std::string::npos) {
        out += html.substr(i);
        break;
      }
      std::string name = tagName(html.substr(i + 1, close - i - 1));
      if (name == "br" || name == "/p") out += '\n';
      i = close;
    } else {
      out += html[i];
    }
  }
  return decodeEntities(out);
}

std::string HtmlText::basicMarkup(const std::string& html) {
  std::string out;
  std::string text;
  auto flush = [&] {
    out += escapeMarkup(decodeEntities(text));
    text.clear();
  };
  for (size_t i = 0; i < html.size(); ++i) {
    if (opensTag(html, i)) {
      size_t close = html.find('>', i);
      if (close == std::string::npos) {
        text += html.substr(i);
        break;
      }
      std::string name = tagName(html.substr(i + 1, close - i - 1));
      flush();
      if (name == "b" || name == "i" || name == "u" || name == "/b" || name == "/i" ||
          name == "/u")
        out += "<" + name + ">";
      else if (name == "br" || name == "/p")
        out += '\n';
      i = close;
    } else {
      text += html[i];
    }
  }
  flush();
  return out;
}

}  // namespace awn
