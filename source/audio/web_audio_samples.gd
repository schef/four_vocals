class_name WebAudioSamples extends RefCounted

static var initialized = false

static func enable_buffer_reuse():
	if initialized:
		return
	initialized = true
	# Godot 4.7.2 duplicates its entire decoded sample for every playback.
	# Web Audio supports multiple sources sharing the same immutable buffer.
	# Keep Godot's source scheduling, volume, position reporting and cleanup.
	# This is an engine-internal optimization: fall back if its shape changes.
	var enabled = JavaScriptBridge.eval("""
		(() => {
			if (typeof GodotAudio === 'undefined' || !GodotAudio.Sample) return false;
			const prototype = GodotAudio.Sample.prototype;
			if (typeof prototype.getAudioBuffer !== 'function' ||
				!prototype.getAudioBuffer.toString().includes('this._duplicateAudioBuffer()')) {
				return false;
			}
			const original = prototype.getAudioBuffer;
			prototype.getAudioBuffer = function () {
				return this._audioBuffer instanceof AudioBuffer ? this._audioBuffer : original.call(this);
			};
			return true;
		})();
	""")
	if not enabled:
		push_warning("Web audio buffer reuse is unavailable in this engine; using standard sample playback.")

static func release(stream: AudioStream):
	if stream == null:
		return
	# Godot 4.7.2 does not expose unregister_stream_as_sample to GDScript.
	# Release only this player's stream after stopping its playback sources.
	JavaScriptBridge.eval("""
		(() => {
			if (typeof GodotAudio === 'undefined' ||
				typeof GodotAudio.Sample?.getSampleOrNull !== 'function') return;
			const sample = GodotAudio.Sample.getSampleOrNull('%s');
			if (sample && typeof sample.clear === 'function') sample.clear();
		})();
	""" % stream.get_instance_id())
