#include "space.h"

#include <SparkyStudios/Audio/Amplitude/Core/Memory.h>

#include <gdextension_interface.h>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>

using namespace godot;

static void start(ModuleInitializationLevel p) {
	if (p != MODULE_INITIALIZATION_LEVEL_SCENE) return;
	SparkyStudios::Audio::Amplitude::MemoryManager::Initialize();
	GDREGISTER_CLASS(dust::AmplitudeSpacePlayback);
	GDREGISTER_CLASS(dust::AmplitudeSpace);
}

// The SDK's memory manager stays: a stream freed after us would still hand its buffers back to it.
static void finish(ModuleInitializationLevel) {}

extern "C" GDExtensionBool GDE_EXPORT dust_audio_init(GDExtensionInterfaceGetProcAddress addr, GDExtensionClassLibraryPtr lib, GDExtensionInitialization *init) {
	GDExtensionBinding::InitObject o(addr, lib, init);
	o.register_initializer(start);
	o.register_terminator(finish);
	o.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return o.init();
}
