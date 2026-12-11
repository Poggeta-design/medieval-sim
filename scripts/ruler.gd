extends RefCounted
## A monarch and their personality traits (all traits range 0..1).

var first_name := ""
var dynasty := ""
var female := false
var age := 30
var ordinal := 1
var ambition := 0.5
var honor := 0.5
var martial := 0.5
var diplomacy := 0.5
var crowned := 0


func traits() -> Array:
	var t: Array = []
	if ambition > 0.75:
		t.append("Ambitious")
	elif ambition < 0.25:
		t.append("Content")
	if honor > 0.75:
		t.append("Honorable")
	elif honor < 0.25:
		t.append("Treacherous")
	if martial > 0.75:
		t.append("Great Commander")
	elif martial < 0.25:
		t.append("Poor Commander")
	if diplomacy > 0.75:
		t.append("Charismatic")
	elif diplomacy < 0.25:
		t.append("Abrasive")
	return t
