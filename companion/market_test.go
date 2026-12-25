package main

import (
	"strings"
	"testing"
)

func TestPrices(t *testing.T) {
	data := `{"market":"forever.normal.alliance.us","updated":1700000000,"cut":0.05,"items":[
 {"id":12360,"min":252500,"qty":4},{"id":12363,"min":159499,"qty":1},{"id":12359,"min":2500,"qty":2},
 {"id":14342,"min":10000,"qty":1},{"id":14256,"min":5000,"qty":2},
 {"id":7068,"min":500,"qty":3},{"id":7077,"min":1000,"qty":1},
 {"id":15409,"min":500,"qty":1},{"id":8150,"min":100,"qty":0}]}`
	s, err := readMarket(strings.NewReader(data), marketChoices()[0].id)
	if err != nil {
		t.Fatal(err)
	}
	if _, err = readMarket(strings.NewReader(data), "another market"); err == nil {
		t.Fatal("accepted wrong market")
	}
	if got := s.estimate("arcanite"); got != (estimate{252500, 161999, 12625, 77876, true}) {
		t.Fatal(got)
	}
	if got := s.estimate("mooncloth"); !got.valid || got.net != -500 {
		t.Fatal(got)
	}
	if got := s.estimate("elemental_fire"); !got.valid || got.net != 425 {
		t.Fatal(got)
	}
	if s.estimate("saltshaker").valid || s.estimate("unknown").valid {
		t.Fatal("invented missing prices")
	}
	list := []cooldown{{key: "mooncloth"}, {key: "arcanite", ready: 99, muted: true}, {key: "elemental_fire", ready: 101}, {key: "saltshaker"}}
	if got := s.total(list, 100); got != (potential{77876, 78301, 1}) {
		t.Fatal(got)
	}
	s.fee = 15
	s.prices[8150] = 100
	if got := s.estimate("saltshaker"); !got.valid || got.net != 325 {
		t.Fatal(got)
	}
	if coins(-77876) != "-7g 78s 76c" || coins(0) != "0c" {
		t.Fatal("gold formatting")
	}
}

func TestMarketSelection(t *testing.T) {
	ids := map[string]bool{}
	for _, h := range marketChoices() {
		ids[h.id] = true
	}
	if len(ids) != 24 || !ids["forever.rppvp.blackwater.eu"] {
		t.Fatal(ids)
	}
}
