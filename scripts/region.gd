extends RefCounted
## One province of the map.

var id := 0
var name := ""
var terrain := 0
var resource := ""
var center := Vector2.ZERO
var cell_count := 0
var neighbors: Array = []
var owner := -1
var culture := -1
var pop := 10.0
var dev := 1
var fort := 0
var unrest := 0.0
var devastation := 0.0
