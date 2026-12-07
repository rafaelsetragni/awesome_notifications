# The portable desktop chat decorator (Windows + Linux). Platform plugins
# include this file and compile AWN_CHAT_SOURCES; they get the core headers by
# linking the core plugin target.

set(AWN_CHAT_DIR "${CMAKE_CURRENT_LIST_DIR}")
set(AWN_CHAT_INCLUDE_DIR "${AWN_CHAT_DIR}/include")
set(AWN_CHAT_SOURCES
  "${AWN_CHAT_DIR}/src/chat.cpp"
)
