extends RefCounted
## A realm: territory, ruler, treasury, army and diplomacy.

var id := 0
var name := ""
var title := "Kingdom"
var rank := 2
var fixed_title := false
var color := Color.WHITE
var alive := true
var culture := 0
var capital := -1
var regions: Array = []
var ruler = null
var gold := 50.0
var income := 0.0
var troops := 5.0
var manpower := 5.0
var max_manpower := 5.0
var stability := 1.0
var war_exhaustion := 0.0
var allies: Array = []
var trade: Array = []
var truces := {}
var regnal := {}
var founded := 0
var fell := -1
var arms_pattern := 0
var arms_metal := 0
var is_player := false
var tax := 1
var stance := 0
var loan_months := 0
var loan_payment := 0.0
var last_offer := -100


func display_name() -> String:
	return "%s of %s" % [title, name]
