package main

import (
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"strings"
	"time"
)

type market struct {
	id, label string
	parts     [3]string
}

var options = [3][]string{{"US", "EU"}, {"Normal", "PvP", "RP", "RP-PvP"}, {"Alliance", "Horde", "Blackwater"}}

func newMarket(region, rule, house string) market {
	id := strings.ToLower("forever." + strings.ReplaceAll(rule, "-", "") + "." + house + "." + region)
	return market{id, region + " / " + rule + " / " + house, [3]string{region, rule, house}}
}

func marketChoices() []market {
	var list []market
	for _, region := range options[0] {
		for _, rule := range options[1] {
			for _, house := range options[2] {
				list = append(list, newMarket(region, rule, house))
			}
		}
	}
	return list
}

type material struct {
	id   int
	name string
	qty  int64
}
type craft struct {
	output material
	inputs []material
}

func one(id int, name string) material { return material{id, name, 1} }
func convert(out, in material) craft   { return craft{out, []material{in}} }

// Quantities per craft on Forever. The reusable Salt Shaker isn't consumed.
var crafts = map[string]craft{
	"mooncloth":             convert(one(14342, "Mooncloth"), material{14256, "Felcloth", 2}),
	"arcanite":              {one(12360, "Arcanite Bar"), []material{one(12363, "Arcane Crystal"), one(12359, "Thorium Bar")}},
	"legionite":             {one(251290, "Legionite Bar"), []material{one(248819, "Fel Crystal"), one(251291, "Heavy Thorium Bar")}},
	"saltshaker":            convert(one(15409, "Refined Deeprock Salt"), one(8150, "Deeprock Salt")),
	"air_to_fire":           convert(one(7078, "Essence of Fire"), one(7082, "Essence of Air")),
	"fire_to_earth":         convert(one(7076, "Essence of Earth"), one(7078, "Essence of Fire")),
	"earth_to_water":        convert(one(7080, "Essence of Water"), one(7076, "Essence of Earth")),
	"water_to_air":          convert(one(7082, "Essence of Air"), one(7080, "Essence of Water")),
	"undeath_to_water":      convert(one(7080, "Essence of Water"), one(12808, "Essence of Undeath")),
	"water_to_undeath":      convert(one(12808, "Essence of Undeath"), one(7080, "Essence of Water")),
	"life_to_earth":         convert(one(7076, "Essence of Earth"), one(12803, "Living Essence")),
	"earth_to_life":         convert(one(12803, "Living Essence"), one(7076, "Essence of Earth")),
	"iron_to_gold":          convert(one(3577, "Gold Bar"), one(3575, "Iron Bar")),
	"mithril_to_truesilver": convert(one(6037, "Truesilver Bar"), one(3860, "Mithril Bar")),
	"elemental_fire":        convert(material{7068, "Elemental Fire", 3}, one(7077, "Heart of Fire")),
}

type snapshot struct {
	market  string
	updated int64
	fee     int64
	prices  map[int]int64
}

func readMarket(r io.Reader, id string) (snapshot, error) {
	var data struct {
		Market  string
		Updated int64
		Cut     float64
		Items   []struct {
			ID       int
			Min, Qty int64
		}
	}
	if err := json.NewDecoder(io.LimitReader(r, 8<<20)).Decode(&data); err != nil {
		return snapshot{}, err
	}
	if data.Market != id || data.Updated <= 0 || (data.Cut != 0.05 && data.Cut != 0.15) || len(data.Items) == 0 {
		return snapshot{}, errors.New("unexpected market response")
	}
	s := snapshot{id, data.Updated, int64(data.Cut*100 + 0.5), make(map[int]int64)}
	for _, item := range data.Items {
		if item.Min > 0 && item.Min < 1<<45 && item.Qty > 0 {
			s.prices[item.ID] = item.Min
		}
	}
	return s, nil
}

func loadMarket(id string) (snapshot, error) {
	client := http.Client{Timeout: 20 * time.Second}
	resp, err := client.Get("https://forever-gold.de/api/v1/prices/" + id)
	if err != nil {
		return snapshot{}, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return snapshot{}, fmt.Errorf("market: %s", resp.Status)
	}
	return readMarket(resp.Body, id)
}

type estimate struct {
	sale, cost, cut, net int64
	valid                bool
}

func (s snapshot) estimate(key string) estimate {
	c, ok := crafts[key]
	if !ok {
		return estimate{}
	}
	sale := s.prices[c.output.id] * c.output.qty
	result := estimate{sale: sale, cut: sale * s.fee / 100, valid: sale > 0}
	for _, m := range c.inputs {
		unit := s.prices[m.id]
		if unit == 0 {
			result.valid = false
		}
		result.cost += unit * m.qty
	}
	if result.valid {
		result.net = sale - result.cost - result.cut
	}
	return result
}

type potential struct {
	ready, all int64
	missing    int
}

func (s snapshot) total(list []cooldown, now int64) potential {
	var p potential
	for _, t := range list {
		e := s.estimate(t.key)
		if !e.valid {
			p.missing++
			continue
		}
		if e.net > 0 {
			p.all += e.net
			if t.ready <= now {
				p.ready += e.net
			}
		}
	}
	return p
}

func coins(n int64) string {
	if n < 0 {
		return "-" + coins(-n)
	}
	if n >= 10000 {
		return fmt.Sprintf("%dg %02ds %02dc", n/10000, n/100%100, n%100)
	}
	if n >= 100 {
		return fmt.Sprintf("%ds %02dc", n/100, n%100)
	}
	return fmt.Sprintf("%dc", n)
}
