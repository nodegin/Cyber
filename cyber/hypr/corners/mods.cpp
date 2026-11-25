// mods.cpp : "hyprctl cybermods" says which modifier keys are down right now. Part of cybercorners.so.
//
// For Cyber's terminal: Alt + click moves the caret at the prompt, a plain click does not
// (ghostty/altclick.zsh). Ghostty reports a click at the prompt to the shell without saying which
// keys were held, so the shell asks here. Hyprland's own Lua could answer for a real keyboard
// (hl.is_key_down), but it does not see virtual keyboards (tests), and "hyprctl eval" cannot
// return a value. The answer is one line:  shift=0 ctrl=0 alt=1 super=0

#include <cstdint>
#include <cstdio>
#include <string>

#define WLR_USE_UNSTABLE
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/input/Keys.hpp>
#include <hyprland/src/ipc/s1/S1.hpp>
#include <hyprland/src/plugins/PluginAPI.hpp>

namespace {
    SP<IPC::Socket1::SCommand> g_cmd;

    bool has(uint8_t mask, Input::eKeyboardModifiers m) {
        return (mask & static_cast<uint8_t>(m)) != 0;
    }
}

void modsInit(HANDLE handle) {
    g_cmd = HyprlandAPI::registerHyprCtlCommand(handle, IPC::Socket1::SCommand{
        .name    = "cybermods",
        .match   = IPC::Socket1::COMMAND_MATCH_EXACT,
        .handler = [](const IPC::Socket1::SRequest&) -> IPC::Socket1::SResponse {
            const auto mask = static_cast<uint8_t>(g_pInputManager->getModsFromAllKBs());
            char       line[64];
            snprintf(line, sizeof(line), "shift=%d ctrl=%d alt=%d super=%d\n", has(mask, Input::HL_MODIFIER_SHIFT), has(mask, Input::HL_MODIFIER_CTRL),
                     has(mask, Input::HL_MODIFIER_ALT), has(mask, Input::HL_MODIFIER_META));
            return IPC::Socket1::SResponse(std::string(line));
        },
    });
}

void modsExit(HANDLE handle) {
    if (g_cmd)
        HyprlandAPI::unregisterHyprCtlCommand(handle, g_cmd);
    g_cmd.reset();
}
