package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

const fixture = `CraftCooldownAlertShared = {
 ["chars"] = {
  ["a"] = { ["name"]="First Last", ["cooldowns"]={
    ["arcanite"]={["known"]=true,["readyAt"]=100.5,},
    ["mooncloth"]={["known"]=true,["readyAt"]=0,},
    ["iron_to_gold"]={["known"]=true,["readyAt"]=10,["suppressed"]=true,},
    ["air_to_fire"]={["known"]=true,["readyAt"]=10,["alerted"]=true,},
    ["elemental_fire"]={["known"]=false,["readyAt"]=10,},
    ["saltshaker"]={["known"]=true,},
  },},
  ["b"] = {["tracking"]=false,["cooldowns"]={
    ["mooncloth"]={["known"]=true,["readyAt"]=90,},},},
 },
}`

func TestCooldowns(t *testing.T) {
	root := t.TempDir()
	dir := filepath.Join(root, "account", "SavedVariables")
	if err := os.MkdirAll(dir, 0700); err != nil {
		t.Fatal(err)
	}
	save := func(data string) {
		if err := os.WriteFile(filepath.Join(dir, "CraftCooldownAlert.lua"), []byte(data), 0600); err != nil {
			t.Fatal(err)
		}
	}
	save(fixture)
	list, _, err := load(root)
	if err != nil || len(list) != 4 || list[0].ready != 0 || !list[1].muted || !list[2].muted {
		t.Fatal(list, err)
	}
	arcanite := list[3]
	if arcanite.character != "First Last" || arcanite.recipe != "Transmute: Arcanite" || arcanite.ready != 101 {
		t.Fatal(arcanite)
	}
	h := history{}
	if len(h.due(list, 100)) != 0 || len(h.due(list, 101)) != 1 {
		t.Fatal("wrong deadline")
	}
	h[arcanite.id] = 101
	path := filepath.Join(root, "notifications.txt")
	if err := h.save(path); err != nil {
		t.Fatal(err)
	}
	h, err = readHistory(path)
	if err != nil || len(h.due(list, 200)) != 0 {
		t.Fatal("duplicate after restart", err)
	}
	save(strings.ReplaceAll(fixture, "100.5", `0,["suppressed"]=true`))
	list, _, err = load(root)
	if err != nil || len(list) != 4 || list[0].id != arcanite.id || list[0].ready != 0 || !list[0].muted || len((history{}).due(list, 200)) != 0 {
		t.Fatal("suppressed without crafting should remain visible and silent", list, err)
	}
	save(strings.ReplaceAll(fixture, "100.5", "300.5"))
	list, _, err = load(root)
	if err != nil || len(h.due(list, 200)) != 0 || len(h.due(list, 301)) != 1 {
		t.Fatal("new craft", err)
	}
	save(fixture[:len(fixture)-1])
	if _, _, err = load(root); err == nil {
		t.Fatal("accepted incomplete save")
	}
}
