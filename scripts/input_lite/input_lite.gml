// A small stand-in for the Input library (offalynne) with the same function names, covering what this game uses.
// The library ran about 30,000 script instructions a frame on Xbox; this works out 14 actions once a frame.
// Kept: keyboard, mouse and one gamepad at a time, rebinding, button icons, menu key repeat, rumble.

input_lite_init();

function input_lite_init()
{
	var _verbs = ["up", "down", "left", "right", "accept", "cancel", "pause", "map",
	              "jump", "attack", "subweapon", "dash", "swap", "aimlock"];
	global.input_count = array_length(_verbs);
	global.input_index = ds_map_create();
	for (var i = 0; i < global.input_count; i++) ds_map_add(global.input_index, _verbs[i], i);
	global.input_state = array_create(global.input_count, 0); // 1 held, 2 just pressed, 4 just released
	global.input_down = array_create(global.input_count, false);
	global.input_frames = array_create(global.input_count, 0); // how long it has been held
	global.input_pad = -1;
	global.input_using_pad = false;
	global.input_scan = undefined; // what to call with the next button, while rebinding
	global.input_scan_left = 0;
	global.input_rumble_left = 0;
	input_system_reset();
	// No room holds input_controller_object, so create it, and again if the game ever removes or deactivates it.
	time_source_start(time_source_create(time_source_global, 1, time_source_units_frames, function()
	{
		if (instance_exists(input_controller_object)) return;
		instance_activate_object(input_controller_object);
		if (!instance_exists(input_controller_object)) instance_create_depth(0, 0, 16000, input_controller_object);
	}, [], -1));
}

// Keys are positive key codes; -1 and -2 are the left and right mouse buttons.
function input_system_reset()
{
	global.input_keys = [[vk_up, ord("W")], [vk_down, ord("S")], [vk_left, ord("A")], [vk_right, ord("D")],
		[vk_space, vk_enter], [vk_backspace], [vk_escape], [vk_tab],
		[vk_space], [-1, vk_enter], [-2, vk_rshift], [vk_control], [ord("E")], [vk_lshift]];
	global.input_pads = [gp_padu, gp_padd, gp_padl, gp_padr, gp_face1, gp_face2, gp_start, gp_select,
		gp_face1, gp_face3, gp_face2, gp_shoulderr, gp_face4, gp_shoulderl];
}

function input_lite_tick()
{
	var _pad = global.input_pad;
	if (_pad < 0 || !gamepad_is_connected(_pad))
	{
		_pad = -1;
		var _devices = gamepad_get_device_count();
		for (var d = 0; d < _devices; d++)
		{
			if (gamepad_is_connected(d)) { _pad = d; global.input_using_pad = true; break; }
		}
		global.input_pad = _pad;
	}

	var _x = 0, _y = 0;
	if (_pad >= 0)
	{
		_x = gamepad_axis_value(_pad, gp_axislh);
		_y = gamepad_axis_value(_pad, gp_axislv);
	}
	var _scanning = !is_undefined(global.input_scan);

	for (var i = 0; i < global.input_count; i++)
	{
		var _key = false;
		var _keys = global.input_keys[i];
		for (var k = array_length(_keys) - 1; k >= 0; k--)
		{
			var _code = _keys[k];
			if (_code > 0) { if (keyboard_check(_code)) _key = true; }
			else if (mouse_check_button(-_code)) _key = true;
		}
		var _button = false;
		if (_pad >= 0)
		{
			_button = gamepad_button_check(_pad, global.input_pads[i]);
			if (i < 4) // the left stick also moves
			{
				if (i == 0 && _y < -0.3) _button = true;
				if (i == 1 && _y > 0.3) _button = true;
				if (i == 2 && _x < -0.3) _button = true;
				if (i == 3 && _x > 0.3) _button = true;
			}
		}
		if (_button) global.input_using_pad = true;
		else if (_key) global.input_using_pad = false;

		var _down = _key || _button;
		var _was = global.input_down[i];
		global.input_down[i] = _down;
		global.input_frames[i] = _down ? global.input_frames[i] + 1 : 0;
		var _state = 0;
		if (!_scanning) _state = (_down ? 1 : 0) | (_down && !_was ? 2 : 0) | (!_down && _was ? 4 : 0);
		global.input_state[i] = _state;
	}

	if (_scanning) input_lite_scan(_pad);

	if (global.input_rumble_left > 0)
	{
		global.input_rumble_left -= 1;
		if (global.input_rumble_left <= 0 && _pad >= 0) gamepad_set_vibration(_pad, 0, 0);
	}
}

function input_lite_scan(_pad)
{
	global.input_scan_left -= 1;
	var _code = 0;
	if (keyboard_check_pressed(vk_anykey)) _code = keyboard_lastkey;
	if (mouse_check_button_pressed(mb_left)) _code = -1;
	if (mouse_check_button_pressed(mb_right)) _code = -2;
	if (_pad >= 0)
	{
		for (var b = gp_face1; b <= gp_padr; b++)
		{
			if (gamepad_button_check_pressed(_pad, b)) _code = b;
		}
	}
	if (_code == vk_escape || global.input_scan_left <= 0) global.input_scan = undefined;
	else if (_code != 0)
	{
		var _done = global.input_scan;
		global.input_scan = undefined;
		_done(_code);
	}
}

function input_check(_verb)          { return (global.input_state[global.input_index[? _verb]] & 1) != 0; }
function input_check_pressed(_verb)  { return (global.input_state[global.input_index[? _verb]] & 2) != 0; }
function input_check_released(_verb) { return (global.input_state[global.input_index[? _verb]] & 4) != 0; }

// -1, 0 or 1 for a pair such as "up", "down".
function input_check_opposing_pressed(_negative, _positive)
{
	return (input_check_pressed(_positive) ? 1 : 0) - (input_check_pressed(_negative) ? 1 : 0);
}

// The same while a direction stays held: first after 30 frames, then every 10.
function input_check_opposing_repeat(_negative, _positive)
{
	var _value = 0;
	var i = global.input_index[? _positive];
	var _held = global.input_frames[i] - 31;
	if ((global.input_state[i] & 1) && _held >= 0 && _held mod 10 == 0) _value += 1;
	i = global.input_index[? _negative];
	_held = global.input_frames[i] - 31;
	if ((global.input_state[i] & 1) && _held >= 0 && _held mod 10 == 0) _value -= 1;
	return _value;
}

function input_binding_get(_verb)
{
	var i = global.input_index[? _verb];
	return global.input_using_pad ? global.input_pads[i] : global.input_keys[i][0];
}

function input_binding_set(_verb, _code)
{
	var i = global.input_index[? _verb];
	if (_code >= gp_face1) global.input_pads[i] = _code;
	else global.input_keys[i] = [_code];
}

// Like input_binding_set, but an action that already used the button takes over the old one.
function input_binding_set_safe(_verb, _code)
{
	var i = global.input_index[? _verb];
	for (var other_verb = 0; other_verb < global.input_count; other_verb++)
	{
		if (other_verb == i) continue;
		if (_code >= gp_face1) { if (global.input_pads[other_verb] == _code) global.input_pads[other_verb] = global.input_pads[i]; }
		else if (global.input_keys[other_verb][0] == _code) global.input_keys[other_verb] = [global.input_keys[i][0]];
	}
	input_binding_set(_verb, _code);
}

function input_binding_scan_start(_callback)
{
	global.input_scan = _callback;
	global.input_scan_left = 600;
}

function input_binding_scan_in_progress()    { return !is_undefined(global.input_scan); }
function input_binding_scan_time_remaining() { return round(global.input_scan_left * 1000 / 60); }

// "lite1;button,key,key;..." with one part per action.
function input_system_export()
{
	var _text = "lite1";
	for (var i = 0; i < global.input_count; i++)
	{
		_text += ";" + string(global.input_pads[i]);
		var _keys = global.input_keys[i];
		for (var k = 0; k < array_length(_keys); k++) _text += "," + string(_keys[k]);
	}
	return _text;
}

// Settings saved by the Input library are ignored, leaving the defaults.
function input_system_import(_text)
{
	if (!is_string(_text) || string_pos("lite1;", _text) != 1) return;
	var _parts = string_split(_text, ";");
	for (var i = 0; i < global.input_count && i + 1 < array_length(_parts); i++)
	{
		var _values = string_split(_parts[i + 1], ",");
		if (array_length(_values) < 2) continue;
		global.input_pads[i] = real(_values[0]);
		var _keys = array_create(array_length(_values) - 1, 0);
		for (var k = 1; k < array_length(_values); k++) _keys[k - 1] = real(_values[k]);
		global.input_keys[i] = _keys;
	}
}

function input_verb_get_icon(_verb)
{
	var i = global.input_index[? _verb];
	if (global.input_using_pad)
	{
		// Frames of sprControls_Xbox.
		var _frame = 0;
		switch (global.input_pads[i])
		{
			case gp_face1: _frame = 0; break;
			case gp_face2: _frame = 1; break;
			case gp_face3: _frame = 2; break;
			case gp_face4: _frame = 3; break;
			case gp_padu: _frame = 4; break;
			case gp_padd: _frame = 5; break;
			case gp_padl: _frame = 6; break;
			case gp_padr: _frame = 7; break;
			case gp_shoulderl: _frame = 8; break;
			case gp_shoulderr: _frame = 9; break;
			case gp_shoulderlb: _frame = 10; break;
			case gp_shoulderrb: _frame = 11; break;
			case gp_stickl: _frame = 12; break;
			case gp_stickr: _frame = 13; break;
			case gp_select: _frame = 14; break;
			case gp_start: _frame = 15; break;
		}
		return "[sprControls_Xbox," + string(_frame) + "]";
	}
	var _key = global.input_keys[i][0];
	switch (_key)
	{
		case -1: return "[[Mouse L]";
		case -2: return "[[Mouse R]";
		case vk_up: return "up";
		case vk_down: return "down";
		case vk_left: return "left";
		case vk_right: return "right";
		case vk_space: return "space";
		case vk_enter: return "enter";
		case vk_escape: return "escape";
		case vk_backspace: return "backspace";
		case vk_tab: return "tab";
		case vk_control: return "control";
		case vk_shift: return "shift";
		case vk_lshift: return "left shift";
		case vk_rshift: return "right shift";
	}
	return chr(_key);
}

function input_vibrate_constant(_strength, _pan, _duration)
{
	if (global.input_pad < 0) return;
	gamepad_set_vibration(global.input_pad, _strength, _strength);
	global.input_rumble_left = _duration;
}
