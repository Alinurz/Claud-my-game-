class_name Body
extends RefCounted
## Один человек на вылазке: свой герой или враг. Только состояние, решения принимает Sortie.

var id := 0
var team := 0                 ## 0 свои, 1 враги
var hero: Dictionary = {}     ## только у своих
var cls := ""                 ## только у врагов
var trade := ""
var soul: Dictionary = {}     ## числа характера, см. Content.soul
var style := "sword"

var pos := Vector2.ZERO
var y := 0.0
var vy := 0.0
var air := false
var stunt := ""               ## заминка или прыжок в пути, см. Stride: vault, trip, teeter, pant
var stunt_t := 0.0
var stunt_len := 0.0
var stunt_to := Vector2.INF
var hurdle := 0.0             ## через сколько секунд снова посмотрит, нельзя ли перемахнуть
var long := 1.0               ## длина шага по манере ходить
var climb := 0.0              ## ещё столько секунд вылезает через край острова
var push := Vector2.ZERO      ## скорость от чужого удара
var run := Vector2.ZERO       ## собственная скорость
var face := 0.0
var radius := 0.2
var size := 1.0
var speed := 1.9
var mass := 1.0

var hp := 100.0                ## кровь: сколько ещё осталось
var max_hp := 100.0
var dmg := 12.0
var mail: Dictionary = {}     ## где латы и сколько удара они держат
var wounds: Dictionary = {}   ## место -> глубина ран, см. Flesh
var lost: Array[String] = []  ## что отрубили
var leak := 0.0               ## столько крови уходит в секунду
var drip := 0.0
var tool := ""                ## что сейчас в руках: от него зависят стойка и приёмы. Пусто: голые руки
var own := ""                 ## своё оружие, за ним возвращаются
var off := ""                 ## щит или сковорода в левой руке
var might := 1.0              ## сила самого человека, без оружия
var pocket := 0               ## камней за пазухой
var want := -1                ## за какой вещью на земле идёт, номер из Sortie.litter
var want_t := 0.0
var aim := ""                 ## куда целит, а при защите: откуда ждёт удара
var hit_at := ""              ## куда попали последний раз
var hit_by: Body
var turned := 0.0             ## только что отбил чужой удар: миг для ответа
var reach := 0.75
var breath := 1.0             ## дыхание: тратится на рывки и защиту
var fear := 0.0
var craft := 0.5              ## боевое умение 0..1: точность, чистота движений, защита
var wit := 0.0                ## сообразительность врага 0..1: окружает, ждёт своих, ловит на ошибке
var wait_t := 0.0             ## сколько уже ждал: враг отставших, крадущийся герой чужого взгляда
var nerve := 0.5              ## стойкость врага
var last_move := ""           ## чем бил в прошлый раз
var role := ""                ## замысел врага: flank обходит, bait выманивает, lurk ждёт в засаде, behind за щитами, back отходит
var role_at := Vector2.INF
var role_t := 0.0
var ran := false              ## уже отступал
var party := 0                ## номер высадки
var rage := 0.0

var act := ""                 ## что делает прямо сейчас: удар, перекат, перевязка
var act_t := 0.0
var act_len := 0.0
var struck := false
var chain := 0                ## сколько ударов подряд без остановки
var then := ""                ## чем продолжит размах
var cool := 0.0               ## пауза до следующего удара
var skill_cd := 0.0
var stun := 0.0
var lying := 0.0              ## сбит с ног, секунд до подъёма
var guard_t := 0.0
var flash := 0.0
var burn := 0.0
var slow := 0.0

var foe: Body                 ## с кем дерётся
var plan := "idle"
var wish := ""                ## какое желание победило, см. Mind.think
var why := ""                 ## почему: показывается игроку
var dread := ""               ## чего боится прямо сейчас
var weak_seen := false
var spirit := ""              ## дух: rage, panic, fear, brave или пусто, см. Spirit
var spirit_t := 0.0           ## сколько он уже такой
var spirit_at := -99.0        ## когда об этом было облачко
var heart := 0.0              ## победа придаёт храбрости, секунд
var think := 0.0
var known: Dictionary = {}    ## кого заметил: номер -> [когда видел, где], см. Sight
var hunch: Dictionary = {}    ## догадки о тех, кого ещё не разглядел: номер -> 0..1
var alert := 0.0              ## 0 спокоен, 1 видит врага
var looked := 0.0             ## когда осматривался последний раз
var ear := Vector2.INF        ## где что-то услышал или потерял врага из виду
var seek_t := 0.0             ## сколько уже проверяет это место
var hunt_t := 0.0             ## сколько уже ищет
var scent := -1.0             ## какой свежести след уже проверил
var track_at := Vector2.INF   ## где оставил последний след
var soft := false             ## от природы ступает тихо
var sneak := false            ## крадётся
var veil := 0.0               ## насколько скрыт кустом
var edge := 1.0               ## замахнулся незамеченным: во сколько раз больнее этот удар
var lair := Vector2.INF       ## куст, в котором прячется
var goal := Vector2.INF
var trust := 0.5              ## доверие к Голосу и страх перед ним, 0..1
var awe := 0.1
var trust_d := 0.0            ## как изменилось доверие за вылазку
var last_sign := ""           ## последний знак Голоса, когда был и послушал ли
var sign_t := -99.0
var agreed := false
var own_will := false         ## идёт к лодке сам, а не по знаку
var no_t := 0.0               ## секунд показывать отказ
var ordered := ""             ## go, kill, save, boat, hide: знак Голоса, который герой принял
var order_at := Vector2.INF
var order_foe: Body
var hold_t := 0.0
var path: Array[Vector2] = []
var path_to := Vector2.INF
var path_t := 0.0
var stall := 0.0
var wedge := 0.0              ## секунд топчется на месте, хотя идёт
var wedge_at := Vector2.INF
var skirt := 0.0              ## обходит помеху, секунд
var skirt_s := 1.0
var spot := 0.0               ## своя сторона вокруг врага
var turn_t := 0.0             ## враг получил право бить

var down := false             ## тяжело ранен, лежит
var bleed := 0.0
var falls := 0
var dead := false
var dead_t := 0.0
var aboard := false
var board := 0.0              ## путь по пристани, 0..1
var carried: Body
var carrier: Body
var held: Body                ## чьим телом прикрывается
var held_by: Body
var held_t := 0.0
var tied: Body                ## с кем сцепились оружием или руками, см. Bind
var lead := false             ## ведёт пару
var grip_p := 0.0             ## перевес в сцепке, -1..1
var grip_t := 0.0             ## через сколько решает, давить дальше или выходить
var wild := 0.0               ## через сколько секунд снова решится на крайнюю меру
var mend: Body                ## кого перевязывает
var kills := 0
var saves := 0
var hurt_sum := 0.0
var last_foe := ""            ## от чьей руки погиб
var last_act := 0.0
var talk_t := 0.0

# для рисовки
var walk := 0.0
var amp := 0.0
var way := 0
var jolt := Vector2.ZERO
var jolt_t := 9.0
var show_t := 0.0


func up() -> bool:
	return not dead and not down and not aboard


func ready() -> bool:
	return act == "" and stunt == "" and held_by == null and stun <= 0.0 and lying <= 0.0 and not air and carrier == null


func dir() -> Vector2:
	return Vector2(sin(face), cos(face))


func v3(h := 0.0) -> Vector3:
	return Vector3(pos.x, y + h, pos.y)
