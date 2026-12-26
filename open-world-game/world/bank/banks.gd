class_name Banks
extends Node3D
## All banks.


func _ready() -> void:
	add_to_group(&"banks")
	for place in BankSites.PLACES:
		var bank := Bank.new()
		bank.data = place
		bank.name = (place.name as String).capitalize().replace(" ", "")
		add_child(bank)


## The one that somebody is in, or null.
func around(where: Vector3) -> Bank:
	for bank: Bank in get_children():
		if bank.holds(where):
			return bank
	return null


func state_text() -> String:
	for bank: Bank in get_children():
		if bank.state_text():
			return bank.state_text()
	return ""
