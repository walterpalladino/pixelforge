class_name TargetProfiles
extends RefCounted
## The machines PixelForge knows. Built-in profiles are listed in built_in(), one
## line per machine (its module's profile class); register() adds others while the
## app runs, as tests do.


## The platforms of the profiles, in the order their first profile comes.
static func platforms() -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	for profile: TargetProfile in all():
		if not found.has(profile.platform):
			found.append(profile.platform)
	return found


## The profiles of one platform, in their order.
static func of_platform(platform: String) -> Array[TargetProfile]:
	var found: Array[TargetProfile] = []
	for profile: TargetProfile in all():
		if profile.platform == platform:
			found.append(profile)
	return found


## A document's target, looked up.
class Choice:
	extends RefCounted
	var profile: TargetProfile
	var mode: TargetMode
	var screen: TargetScreen

	func describe() -> String:
		return profile.describe(mode, screen)


static var _profiles: Array[TargetProfile] = []
static var _loaded: bool = false


static func all() -> Array[TargetProfile]:
	_load()
	return _profiles.duplicate()


static func find(profile_id: StringName) -> TargetProfile:
	_load()
	for profile: TargetProfile in _profiles:
		if profile.id == profile_id:
			return profile
	return null


## Adds a profile, replacing one with the same id.
static func register(profile: TargetProfile) -> void:
	_load()
	unregister(profile.id)
	_profiles.append(profile)


static func unregister(profile_id: StringName) -> void:
	_load()
	for at: int in range(_profiles.size() - 1, -1, -1):
		if _profiles[at].id == profile_id:
			_profiles.remove_at(at)


## The target `document` was made for, or null when it has none or names a
## profile, mode or screen PixelForge does not know.
static func choice_of(document: Document) -> Choice:
	if not document.has_target():
		return null
	var profile: TargetProfile = find(document.target_profile)
	var mode: TargetMode = profile.get_mode(document.target_mode) if profile != null else null
	var screen: TargetScreen = mode.get_screen(document.target_screen) if mode != null else null
	if screen == null:
		return null
	var choice: Choice = Choice.new()
	choice.profile = profile
	choice.mode = mode
	choice.screen = screen
	return choice


## The profiles shipped with PixelForge, in the order the New dialog lists them:
## one line per machine, such as `ZxSpectrumProfile.new(),`.
static func built_in() -> Array[TargetProfile]:
	var profiles: Array[TargetProfile] = [
		ZxSpectrumProfile.new(),
		C64Profile.new(),
		AmigaProfile.new(),
		AmigaEcsProfile.new(),
		VgaProfile.new(),
	]
	return profiles


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_profiles = built_in()
