#include "taskbar_badge.h"

#include <shobjidl.h>

#include <algorithm>
#include <memory>
#include <string>

// GDI+ uses the min/max macros of windows.h, which NOMINMAX removes.
namespace Gdiplus {
using std::max;
using std::min;
}  // namespace Gdiplus
#include <gdiplus.h>

#include <winrt/Windows.Data.Xml.Dom.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.UI.Notifications.h>

namespace awesome_notifications {

namespace {

using winrt::Windows::Data::Xml::Dom::XmlElement;
using winrt::Windows::UI::Notifications::BadgeNotification;
using winrt::Windows::UI::Notifications::BadgeTemplateType;
using winrt::Windows::UI::Notifications::BadgeUpdateManager;

/// Above this the overlay reads "99+", as the system badge does.
constexpr int64_t kMaxShown = 99;

std::wstring Label(int64_t count) {
  return count > kMaxShown ? L"99+" : std::to_wstring(count);
}

int DpiOf(HWND window) {
  UINT dpi = window ? ::GetDpiForWindow(window) : 0;
  return dpi ? static_cast<int>(dpi) : USER_DEFAULT_SCREEN_DPI;
}

}  // namespace

TaskbarBadge::TaskbarBadge(bool packaged, std::function<HWND()> window)
    : packaged_(packaged), window_(std::move(window)) {
  if (!packaged_) {
    Gdiplus::GdiplusStartupInput input;
    if (Gdiplus::GdiplusStartup(&gdiplusToken_, &input, nullptr) != Gdiplus::Ok)
      gdiplusToken_ = 0;
  }
}

TaskbarBadge::~TaskbarBadge() {
  if (gdiplusToken_) Gdiplus::GdiplusShutdown(gdiplusToken_);
}

UINT TaskbarBadge::TaskbarButtonCreatedMessage() {
  static const UINT message = ::RegisterWindowMessageW(L"TaskbarButtonCreated");
  return message;
}

void TaskbarBadge::Set(int64_t count) {
  count_ = std::max<int64_t>(count, 0);
  if (packaged_)
    SetSystemBadge(count_);
  else
    SetOverlay(count_);
}

void TaskbarBadge::SetSystemBadge(int64_t count) {
  try {
    auto updater = BadgeUpdateManager::CreateBadgeUpdaterForApplication();
    if (count == 0) {
      updater.Clear();
      return;
    }
    auto xml = BadgeUpdateManager::GetTemplateContent(BadgeTemplateType::BadgeNumber);
    xml.SelectSingleNode(L"/badge").as<XmlElement>().SetAttribute(
        L"value", winrt::to_hstring(count));
    updater.Update(BadgeNotification(xml));
  } catch (const winrt::hresult_error&) {
  }
}

void TaskbarBadge::SetOverlay(int64_t count) {
  HWND window = window_ ? window_() : nullptr;
  if (!window) return;

  ITaskbarList3* taskbar = nullptr;
  if (FAILED(::CoCreateInstance(CLSID_TaskbarList, nullptr, CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&taskbar))))
    return;
  if (SUCCEEDED(taskbar->HrInit())) {
    if (count == 0) {
      taskbar->SetOverlayIcon(window, nullptr, nullptr);
    } else {
      HICON icon =
          RenderIcon(count, ::GetSystemMetricsForDpi(SM_CXSMICON, DpiOf(window)));
      std::wstring description = Label(count) + L" new notifications";
      // The taskbar keeps its own copy of the icon.
      taskbar->SetOverlayIcon(window, icon, description.c_str());
      if (icon) ::DestroyIcon(icon);
    }
  }
  taskbar->Release();
}

HICON TaskbarBadge::RenderIcon(int64_t count, int size) {
  if (!gdiplusToken_ || size <= 0) return nullptr;
  Gdiplus::Bitmap bitmap(size, size, PixelFormat32bppARGB);
  {
    Gdiplus::Graphics graphics(&bitmap);
    graphics.SetSmoothingMode(Gdiplus::SmoothingModeAntiAlias);
    graphics.SetTextRenderingHint(Gdiplus::TextRenderingHintAntiAliasGridFit);
    graphics.Clear(Gdiplus::Color(0, 0, 0, 0));

    const auto extent = static_cast<Gdiplus::REAL>(size);
    Gdiplus::SolidBrush background(Gdiplus::Color(255, 211, 47, 47));
    graphics.FillEllipse(&background, 0.0f, 0.0f, extent, extent);

    std::wstring text = Label(count);
    // Fewer digits, larger type; "99+" still fits the circle.
    const Gdiplus::REAL ratio = text.size() == 1 ? 0.72f : text.size() == 2 ? 0.58f : 0.42f;
    Gdiplus::Font font(L"Segoe UI", extent * ratio, Gdiplus::FontStyleBold, Gdiplus::UnitPixel);
    Gdiplus::StringFormat format;
    format.SetAlignment(Gdiplus::StringAlignmentCenter);
    format.SetLineAlignment(Gdiplus::StringAlignmentCenter);
    format.SetFormatFlags(Gdiplus::StringFormatFlagsNoWrap);
    Gdiplus::SolidBrush foreground(Gdiplus::Color(255, 255, 255, 255));
    Gdiplus::RectF box(0.0f, 0.0f, extent, extent);
    graphics.DrawString(text.c_str(), static_cast<INT>(text.size()), &font, box, &format,
                        &foreground);
  }
  HICON icon = nullptr;
  if (bitmap.GetHICON(&icon) != Gdiplus::Ok) return nullptr;
  return icon;
}

}  // namespace awesome_notifications
