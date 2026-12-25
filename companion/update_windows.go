package main

import (
	"errors"
	"flag"
	"fmt"
	"os"
	"os/exec"
	"time"
	"unsafe"

	"github.com/lxn/win"
	"golang.org/x/sys/windows"
)

const (
	updateMsg      = win.WM_APP + 3
	updateTimer    = 3
	updateInterval = 6 * time.Hour
)

type updateResult struct {
	data []byte
	err  error
}

var (
	updateButton win.HWND
	checking     bool
	results      = make(chan updateResult, 1)
)

func updateLabel(label string) {
	buttons[updateButton].name = label
	user32.NewProc("SetWindowTextW").Call(uintptr(updateButton), uintptr(unsafe.Pointer(str(label))))
	win.InvalidateRect(updateButton, nil, false)
}

func checkUpdates(manual bool) {
	if checking {
		return
	}
	checking = true
	updateLabel("Checking...")
	go func() {
		var result updateResult
		c, err := check(version, fetch)
		if err == nil && c.version != "" {
			result.data, err = c.download(fetch)
		}
		result.err = err
		results <- result
		win.PostMessage(mainWindow, updateMsg, uintptr(win.BoolToBOOL(manual)), 0)
	}()
}

func finishCheck(manual bool) {
	var result updateResult
	select {
	case result = <-results:
	default:
		return
	}
	checking = false
	err := result.err
	if err == nil && result.data != nil {
		var exe string
		exe, err = os.Executable()
		if err == nil {
			hidden := !win.IsWindowVisible(mainWindow) || win.IsIconic(mainWindow)
			err = install(exe, backupName(exe, os.Getpid()), result.data, func() error { return restart(exe, hidden) })
		}
		if err == nil {
			win.PostQuitMessage(0)
			return
		}
	}
	if err != nil {
		updateLabel("Retry update")
		if manual {
			win.MessageBox(mainWindow, str("Could not update Craft Cooldown Alert.\n"+err.Error()), str(title), win.MB_ICONERROR)
		}
	} else if manual {
		updateLabel("Up to date")
	} else {
		updateLabel("Check for updates")
	}
}

func eventName(pid int) *uint16             { return str(fmt.Sprintf(`Local\CraftCooldownAlert.Ready.%d`, pid)) }
func backupName(exe string, pid int) string { return fmt.Sprintf("%s.previous-%d", exe, pid) }

func restart(exe string, hidden bool) error {
	event, err := windows.CreateEvent(nil, 1, 0, eventName(os.Getpid()))
	if err != nil {
		return err
	}
	defer windows.CloseHandle(event)
	args := []string{"--handoff"}
	if hidden {
		args = append(args, "--tray")
	}
	cmd := exec.Command(exe, append(args, flag.Args()...)...)
	if err = cmd.Start(); err != nil {
		return err
	}
	ready, err := windows.WaitForSingleObject(event, 10000)
	if err != nil || ready != windows.WAIT_OBJECT_0 {
		cmd.Process.Kill()
		cmd.Wait()
		return errors.New("replacement failed to start")
	}
	_ = cmd.Process.Release()
	return nil
}

// Only the new process removes its predecessor, after Windows releases the file.
func acknowledge() bool {
	pid := os.Getppid()
	event, err := windows.OpenEvent(windows.EVENT_MODIFY_STATE, false, eventName(pid))
	if err != nil {
		return false
	}
	defer windows.CloseHandle(event)
	parent, err := windows.OpenProcess(windows.SYNCHRONIZE, false, uint32(pid))
	if err != nil {
		return false
	}
	if windows.SetEvent(event) != nil {
		windows.CloseHandle(parent)
		return false
	}
	go func() {
		defer windows.CloseHandle(parent)
		done, err := windows.WaitForSingleObject(parent, 30000)
		if err == nil && done == windows.WAIT_OBJECT_0 {
			if exe, err := os.Executable(); err == nil {
				os.Remove(backupName(exe, pid))
			}
		}
	}()
	return true
}
