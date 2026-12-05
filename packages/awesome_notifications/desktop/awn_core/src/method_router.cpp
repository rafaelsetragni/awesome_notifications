#include "awn/method_router.h"

#include "awn/definitions.h"
#include "awn/exception.h"

namespace awn {

namespace {
// What a desktop notification server lets the user turn on or off: the
// notification itself and its sound. Everything else (badge, vibration,
// light, critical alerts, full-screen, …) has no desktop meaning.
bool isDesktopPermission(const std::string& name) {
  return name == "Alert" || name == "Sound";
}

// 0.12.1 Android: a permission query on a channel that doesn't exist fails.
bool unknownChannel(AwesomeNotifications& core, const Value& arguments,
                    const MethodError& error) {
  if (!error || !arguments.isMap()) return false;
  auto key = getString(arguments.map(), defs::NOTIFICATION_CHANNEL_KEY);
  if (!key || core.channel(*key)) return false;
  error(exception_code::INVALID_ARGUMENTS, "Channel " + *key + " does not exist.",
        Value(std::string(exception_code::DETAILED_INVALID_ARGUMENTS) + ".channel.key"));
  return true;
}
}  // namespace

AwesomeMethodRouter::AwesomeMethodRouter(AwesomeNotifications& core) : core_(core) {}

bool AwesomeMethodRouter::handle(const std::string& method, const Value& arguments,
                                 MethodResult result) {
  return handle(method, arguments, std::move(result), nullptr);
}

bool AwesomeMethodRouter::handle(const std::string& method, const Value& arguments,
                                 MethodResult result, MethodError error) {
  if (method == "initialize") {
    core_.initialize(getList(arguments.map(), defs::INITIALIZE_CHANNELS));
    result(Value(true));
  } else if (method == "getLocalTimeZoneIdentifier") {
    result(Value(core_.localTimeZone()));
  } else if (method == "getUtcTimeZoneIdentifier") {
    result(Value("GMT"));  // 0.12.1's name for it
  } else if (method == "setEventHandles") {
    // Background isolate handles; events are delivered live through the
    // channel, so just acknowledge.
    result(Value(true));
  } else if (method == "getInitialAction") {
    bool removeFromEvents = arguments.asBool().value_or(false);
    core_.getInitialAction(removeFromEvents, [result](const Value& action) { result(action); });
  } else if (method == "isNotificationAllowed") {
    core_.isNotificationAllowed([result](bool allowed) { result(Value(allowed)); });
  } else if (method == "requestNotifications") {
    // Dart expects back the permissions still MISSING after the request.
    ValueList requested = getList(arguments.map(), defs::NOTIFICATION_PERMISSIONS);
    core_.requestPermission([result, requested](bool granted) {
      result(granted ? Value(ValueList{}) : Value(requested));
    });
  } else if (method == "checkPermissions") {
    if (unknownChannel(core_, arguments, error)) return true;
    // The requested permissions that are granted now.
    ValueList requested = getList(arguments.map(), defs::NOTIFICATION_PERMISSIONS);
    core_.isNotificationAllowed([result, requested](bool allowed) {
      ValueList granted;
      if (allowed)
        for (const auto& permission : requested)
          if (isDesktopPermission(permission.asString().value_or(""))) granted.push_back(permission);
      result(Value(granted));
    });
  } else if (method == "getPermissionStatuses") {
    if (unknownChannel(core_, arguments, error)) return true;
    // 0.12.1 contract: permission name -> granted | denied | notSupported.
    ValueList requested = getList(arguments.map(), defs::NOTIFICATION_PERMISSIONS);
    core_.isNotificationAllowed([result, requested](bool allowed) {
      ValueMap statuses;
      for (const auto& permission : requested) {
        std::string name = permission.asString().value_or("");
        if (name.empty()) continue;
        statuses[name] = Value(!isDesktopPermission(name) ? "notSupported"
                               : allowed                  ? "granted"
                                                          : "denied");
      }
      result(Value(statuses));
    });
  } else if (method == "shouldShowRationale") {
    if (unknownChannel(core_, arguments, error)) return true;
    // The requested permissions the user must allow in the system's settings.
    ValueList requested = getList(arguments.map(), defs::NOTIFICATION_PERMISSIONS);
    core_.isNotificationAllowed([result, requested](bool allowed) {
      ValueList needed;
      if (!allowed)
        for (const auto& permission : requested)
          if (isDesktopPermission(permission.asString().value_or(""))) needed.push_back(permission);
      result(Value(needed));
    });
  } else if (method == "showNotificationPage" || method == "showAlarmPage" ||
             method == "showGlobalDndPage") {
    core_.presenter()->openSettings();
    result(Value(ValueList{}));
  } else if (method == "getAppLifeCycle") {
    result(Value(std::string(toWire(core_.currentLifeCycle()))));
  } else if (method == "getDrawableData") {
    // Android resources don't exist on desktop: 0.12.1 Android answered a
    // reference it could not find with this error.
    auto reference = arguments.asString();
    if (!error) {
      result(Value());
    } else if (!reference) {
      error(exception_code::INVALID_ARGUMENTS, "Bitmap reference is required",
            Value(std::string(exception_code::DETAILED_INVALID_ARGUMENTS) + ".bitmapReference"));
    } else {
      error("BACKGROUND_EXECUTION_EXCEPTION", "File '" + *reference + "' not found or invalid",
            Value(std::string(exception_code::DETAILED_INVALID_ARGUMENTS) + ".bitmap.reference"));
    }
  } else if (method == "removeNotificationChannel") {
    auto key = arguments.asString();
    if (key && !key->empty()) {
      core_.removeChannel(*key);
      result(Value(true));  // 0.12.1: even when there was none
    } else if (error) {
      error(exception_code::INVALID_ARGUMENTS, "Empty channel key",
            Value(std::string(exception_code::DETAILED_INVALID_ARGUMENTS) + ".channel.key"));
    } else {
      result(Value(false));
    }
  } else if (method == "getBadgeCount") {
    result(Value(core_.badge()));
  } else if (method == "setBadgeCount") {
    auto count = arguments.asInt();
    if (count && *count >= 0) {
      core_.setBadge(*count);
      result(Value(true));
    } else if (error) {
      error(exception_code::INVALID_ARGUMENTS, "Invalid Badge value",
            Value(std::string(exception_code::DETAILED_INVALID_ARGUMENTS) + ".badge.value"));
    } else {
      result(Value(false));
    }
  } else if (method == "incBadgeCount") {
    core_.setBadge(core_.badge() + 1);
    result(Value(core_.badge()));
  } else if (method == "decBadgeCount") {
    core_.setBadge(core_.badge() - 1);
    result(Value(core_.badge()));
  } else if (method == "resetBadge") {
    core_.setBadge(0);
    result(Value());
  } else if (method == "setNotificationChannel") {
    if (arguments.isMap()) core_.setChannel(arguments.map());
    result(Value(true));
  } else if (method == "createNewNotification") {
    if (!arguments.isMap()) {
      result(Value(false));
    } else {
      core_.createNotification(
          arguments.map(), [result](bool created) { result(Value(created)); },
          [result, error](const AwesomeNotificationsException& exception) {
            if (error)
              error(exception.code(), exception.what(), Value(exception.details()));
            else
              result(Value());
          });
    }
  } else if (method == "dismissNotification") {
    if (auto id = arguments.asInt()) core_.dismiss(*id);
    result(Value(true));
  } else if (method == "cancelNotification") {
    if (auto id = arguments.asInt()) core_.cancel(*id);
    result(Value(true));
  } else if (method == "dismissNotificationsByChannelKey") {
    if (auto key = arguments.asString()) core_.dismissByChannelKey(*key);
    result(Value(true));
  } else if (method == "cancelNotificationsByChannelKey") {
    if (auto key = arguments.asString()) core_.cancelByChannelKey(*key);
    result(Value(true));
  } else if (method == "dismissNotificationsByGroupKey") {
    if (auto key = arguments.asString()) core_.dismissByGroupKey(*key);
    result(Value(true));
  } else if (method == "cancelNotificationsByGroupKey") {
    if (auto key = arguments.asString()) core_.cancelByGroupKey(*key);
    result(Value(true));
  } else if (method == "isNotificationActive") {
    if (auto id = arguments.asInt()) {
      result(Value(core_.isActiveOnStatusBar(*id)));
    } else if (error) {
      error(exception_code::MISSING_ARGUMENTS, "Id is required",
            Value(exception_code::DETAILED_REQUIRED_ARGUMENTS));
    } else {
      result(Value(false));
    }
  } else if (method == "getAllActiveNotificationIds") {
    ValueList ids;
    for (auto id : core_.activeIdsOnStatusBar()) ids.emplace_back(id);
    result(Value(std::move(ids)));
  } else if (method == "dismissAllNotifications") {
    core_.dismissAll();
    result(Value(true));
  } else if (method == "cancelAllNotifications") {
    core_.cancelAll();
    result(Value(true));
  } else {
    // Let registered decorators (scheduling, localization, …) answer.
    return AwesomeMethodHandlerRegistry::shared().handle(method, arguments, std::move(result),
                                                         std::move(error));
  }
  return true;
}

}  // namespace awn
