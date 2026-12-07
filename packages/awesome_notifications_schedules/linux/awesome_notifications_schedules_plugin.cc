#include "include/awesome_notifications_schedules/awesome_notifications_schedules_plugin.h"

#include <flutter_linux/flutter_linux.h>

#include "awn/registries.h"
#include "awn_schedules/schedules.h"

#define AWESOME_NOTIFICATIONS_SCHEDULES_PLUGIN(obj)                                     \
  (G_TYPE_CHECK_INSTANCE_CAST((obj), awesome_notifications_schedules_plugin_get_type(), \
                              AwesomeNotificationsSchedulesPlugin))

struct _AwesomeNotificationsSchedulesPlugin {
  GObject parent_instance;
};

G_DEFINE_TYPE(AwesomeNotificationsSchedulesPlugin, awesome_notifications_schedules_plugin,
              g_object_get_type())

static void awesome_notifications_schedules_plugin_class_init(
    AwesomeNotificationsSchedulesPluginClass* klass) {}

static void awesome_notifications_schedules_plugin_init(AwesomeNotificationsSchedulesPlugin* self) {}

void awesome_notifications_schedules_plugin_register_with_registrar(FlPluginRegistrar* registrar) {
  // Plugins register alphabetically, so the core plugin already configured the
  // engine. Its presenter finds each next occurrence of a repeating schedule
  // itself, through awn_schedules_next_date (next_date.h), in the app and in
  // its keeper process alike.
  awn_schedules::RegisterSchedules();
}
