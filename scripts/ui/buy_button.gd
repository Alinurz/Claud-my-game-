class_name BuyButton
extends Button
## Единственная кнопка, которая тратит монеты. Стоит внизу панели, на ней всегда «Купить» и цена.
## Срабатывает, только если палец опустился на неё, когда она уже была на экране, и там же поднялся:
## касание плитки, после которого панель перерисовалась, покупкой стать не может.

signal bought

const ARM_MS := 300
var _born := 0
var _ready_to_buy := false


## cost < 0: покупать нечего, на кнопке пояснение idle.
func _init(cost: int, coins: int, width: float, idle := "") -> void:
	Ui.style_button(self, Ui.CORAL, width)
	if cost < 0:
		text = idle
	elif coins >= cost:
		text = "Купить за %d" % cost
	else:
		text = "Купить за %d (не хватает %d)" % [cost, cost - coins]
	disabled = cost < 0 or coins < cost
	button_down.connect(func() -> void: _ready_to_buy = _born > 0 and Time.get_ticks_msec() - _born >= ARM_MS)
	pressed.connect(func() -> void:
		if _ready_to_buy:
			_ready_to_buy = false
			disabled = true  # одно нажатие, одна покупка
			bought.emit())


func _process(_dt: float) -> void:
	# отсчёт идёт с первого кадра, где кнопка уже стоит на своём месте
	_born = Time.get_ticks_msec()
	set_process(false)
