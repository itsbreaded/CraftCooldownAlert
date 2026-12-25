package main

import (
	"flag"
	"os"
	"path/filepath"
	"unsafe"

	"github.com/lxn/win"
	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/registry"
)

const (
	startupKey     = `Software\Microsoft\Windows\CurrentVersion\Run`
	startupName    = "CraftCooldownAlert"
	preferencesKey = `Software\CraftCooldownAlert`
)

var (
	startWithWindows          bool
	closeToTray               = true
	startupButton, trayButton win.HWND
)

func loadPreferences() {
	if k, err := registry.OpenKey(registry.CURRENT_USER, startupKey, registry.QUERY_VALUE); err == nil {
		value, _, err := k.GetStringValue(startupName)
		startWithWindows = err == nil && value != ""
		k.Close()
	}
	if k, err := registry.OpenKey(registry.CURRENT_USER, preferencesKey, registry.QUERY_VALUE); err == nil {
		value, _, err := k.GetIntegerValue("CloseToTray")
		if err == nil {
			closeToTray = value != 0
		}
		k.Close()
	}
}

func saveStartup(enabled bool) error {
	k, _, err := registry.CreateKey(registry.CURRENT_USER, startupKey, registry.SET_VALUE)
	if err != nil {
		return err
	}
	defer k.Close()
	if !enabled {
		err = k.DeleteValue(startupName)
		if err == registry.ErrNotExist {
			return nil
		}
		return err
	}
	exe, err := os.Executable()
	if err != nil {
		return err
	}
	args := []string{exe, "--tray"}
	if flag.NArg() > 0 {
		root, err := filepath.Abs(flag.Arg(0))
		if err != nil {
			return err
		}
		args = append(args, root)
	}
	return k.SetStringValue(startupName, windows.ComposeCommandLine(args))
}

func saveTray(enabled bool) error {
	k, _, err := registry.CreateKey(registry.CURRENT_USER, preferencesKey, registry.SET_VALUE)
	if err != nil {
		return err
	}
	defer k.Close()
	var value uint32
	if enabled {
		value = 1
	}
	return k.SetDWordValue("CloseToTray", value)
}

func toggle(h win.HWND, setting *bool, save func(bool) error) {
	if err := save(!*setting); err != nil {
		win.MessageBox(mainWindow, str("Could not save this setting.\n"+err.Error()), str(title), win.MB_ICONERROR)
		return
	}
	*setting = !*setting
	updateSwitch(h, *setting)
}

func updateSwitch(h win.HWND, enabled bool) {
	state := "Off"
	if enabled {
		state = "On"
	}
	user32.NewProc("SetWindowTextW").Call(uintptr(h), uintptr(unsafe.Pointer(str(buttons[h].name+", "+state))))
	win.InvalidateRect(h, nil, false)
}
