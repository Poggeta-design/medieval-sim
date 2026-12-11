extends RefCounted
## An ongoing war between two sides.

var id := 0
var name := ""
var reason := ""
var attackers: Array = []
var defenders: Array = []
var att_leader := -1
var def_leader := -1
var score := 0.0
var start := 0
var ended := false
