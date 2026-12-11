extends RefCounted
## Random medieval-sounding names.

const PRE := ["Ar", "Bel", "Cor", "Dun", "El", "Fal", "Gar", "Hal", "Ir", "Kel", "Lor", "Mar", "Nor", "Os", "Ral", "Sar", "Tor", "Val", "Wes", "Ys", "Bran", "Cal", "Dra", "Eth", "Gwen", "Har", "Mor", "Rhe", "Thal", "Vor", "Ast", "Bry", "Cael", "Dor", "Ul", "Kar", "Lin", "Sel", "Aus", "Hel"]
const MID := ["a", "e", "i", "o", "an", "en", "on", "ar", "or", "ia", "u", "el", "ir", "", "", "", ""]
const SUF := ["mark", "land", "heim", "dor", "gard", "mere", "wick", "ford", "burg", "vale", "moor", "ria", "nia", "stan", "holt", "shire", "thal", "mont", "garth", "ross", "dale", "wyn"]
const DYN_SUF := ["ing", "son", "ard", "ville", "ford", "mont", "court", "wood", "berg", "ius", "ac", "ez"]
const MALE := ["Aldric", "Bertram", "Conrad", "Edmund", "Godfrey", "Harald", "Leopold", "Magnus", "Osric", "Roland", "Sigmund", "Theobald", "Ulric", "Wilhelm", "Baldwin", "Casimir", "Dietrich", "Frederick", "Geoffrey", "Henry", "Lothar", "Otto", "Philip", "Rainald", "Stephen", "Tancred", "Vladislav", "Wenceslas", "Alaric", "Bohemond", "Cedric", "Eadric", "Fulk", "Guy", "Hugh", "Ivo", "Raymond", "Sancho"]
const FEMALE := ["Adela", "Beatrix", "Constance", "Eleanor", "Gisela", "Hedwig", "Isolde", "Matilda", "Rosamund", "Sibylla", "Urraca", "Yolanda", "Agnes", "Blanche", "Cunigunde", "Ermengarde", "Ingrid", "Margarethe", "Petronilla", "Theodora", "Melisende", "Berengaria"]


static func _pick(rng: RandomNumberGenerator, arr: Array) -> String:
	return str(arr[rng.randi() % arr.size()])


static func place(rng: RandomNumberGenerator) -> String:
	return _pick(rng, PRE) + _pick(rng, MID) + _pick(rng, SUF)


static func region(rng: RandomNumberGenerator) -> String:
	var n := _pick(rng, PRE) + _pick(rng, MID)
	if rng.randf() < 0.6:
		n += _pick(rng, SUF)
	return n


static func dynasty(rng: RandomNumberGenerator) -> String:
	return _pick(rng, PRE) + _pick(rng, MID) + _pick(rng, DYN_SUF)


static func person(rng: RandomNumberGenerator, female: bool) -> String:
	return _pick(rng, FEMALE) if female else _pick(rng, MALE)


static func roman(n: int) -> String:
	var vals := [10, 9, 5, 4, 1]
	var syms := ["X", "IX", "V", "IV", "I"]
	var out := ""
	var x := n
	for i in vals.size():
		while x >= int(vals[i]):
			out += str(syms[i])
			x -= int(vals[i])
	return out
