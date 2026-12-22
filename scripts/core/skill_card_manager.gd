class_name SkillCardManager
extends RefCounted
## Blue Archive-style Skill Card Hand + Queue Rotation system.
## - Each active party unit (Combat + Support) contributes 1 EX Skill Card.
## - Hand holds up to `hand_size` (default 3) cards.
## - Next Card shows the front of the queue when queue is non-empty.
## - Using a card rotates it to the back of the queue and draws the next card.
## - If party size <= hand_size, the used card returns to the hand.
## - Defeated units have their cards removed from hand and queue.

signal hand_updated(hand: Array, next_card: CardEntry)

class CardEntry:
	var owner_unit: Node # CombatUnit or SupportUnit
	var unit_data: UnitData
	var skill_data: SkillData

	func _init(p_owner: Node, p_unit_data: UnitData, p_skill_data: SkillData) -> void:
		owner_unit = p_owner
		unit_data = p_unit_data
		skill_data = p_skill_data

var hand_size: int = 3
var hand: Array[CardEntry] = []
var queue: Array[CardEntry] = []

func initialize(party_units: Array, p_hand_size: int = 3, shuffle_deck: bool = true, ordered_unit_ids: Array[String] = []) -> void:
	hand_size = maxi(1, p_hand_size)
	hand.clear()
	queue.clear()

	var pool: Array[CardEntry] = []
	for u in party_units:
		if u == null or u.unit_data == null or u.unit_data.ex_skill == null:
			continue
		pool.append(CardEntry.new(u, u.unit_data, u.unit_data.ex_skill))

	if not ordered_unit_ids.is_empty():
		var ordered_pool: Array[CardEntry] = []
		for uid in ordered_unit_ids:
			for entry in pool:
				if entry.unit_data.unit_id == uid and not ordered_pool.has(entry):
					ordered_pool.append(entry)
		for entry in pool:
			if not ordered_pool.has(entry):
				ordered_pool.append(entry)
		pool = ordered_pool
	elif shuffle_deck:
		pool.shuffle()

	for entry in pool:
		if hand.size() < hand_size:
			hand.append(entry)
		else:
			queue.append(entry)

	hand_updated.emit(hand, get_next_card())

func get_next_card() -> CardEntry:
	if queue.is_empty():
		return null
	return queue[0]

func get_card_at(index: int) -> CardEntry:
	if index < 0 or index >= hand.size():
		return null
	return hand[index]

## Called ONLY after a skill is validated, cost spent, and execution started.
func consume_and_rotate(hand_index: int) -> void:
	if hand_index < 0 or hand_index >= hand.size():
		return
	var used_card: CardEntry = hand[hand_index]
	if queue.is_empty():
		# Party size <= hand_size: card rotates back into the hand (move to rightmost slot)
		hand.remove_at(hand_index)
		hand.append(used_card)
	else:
		# Replace slot with next card from queue and put used card at back of queue
		var next_card: CardEntry = queue.pop_front()
		hand[hand_index] = next_card
		queue.append(used_card)
	hand_updated.emit(hand, get_next_card())

func remove_cards_for_unit(unit: Node) -> void:
	var changed := false
	for i in range(hand.size() - 1, -1, -1):
		if hand[i].owner_unit == unit:
			hand.remove_at(i)
			changed = true
	for i in range(queue.size() - 1, -1, -1):
		if queue[i].owner_unit == unit:
			queue.remove_at(i)
			changed = true
	# Refill hand from queue if slots opened
	while hand.size() < hand_size and not queue.is_empty():
		hand.append(queue.pop_front())
		changed = true
	if changed:
		hand_updated.emit(hand, get_next_card())

func add_owner_card_if_missing(unit: Node) -> void:
	if unit == null or unit.unit_data == null or unit.unit_data.ex_skill == null:
		return
	for c in hand:
		if c.owner_unit == unit:
			return
	for c in queue:
		if c.owner_unit == unit:
			return
	var entry := CardEntry.new(unit, unit.unit_data, unit.unit_data.ex_skill)
	if hand.size() < hand_size:
		hand.append(entry)
	else:
		queue.append(entry)
	hand_updated.emit(hand, get_next_card())
