package debug;

import flixel.FlxG;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.text.TextField;
import openfl.text.TextFormat;
import openfl.system.System;

/**
	The FPS class provides an easy-to-use monitor to display
	the current frame rate of an OpenFL project
**/
class FPSCounter extends TextField
{
	/**
		The current frame rate, expressed using frames-per-second
	**/
	public var currentFPS(default, null):Int;

	/**
		The current memory usage (WARNING: this is NOT your total program memory usage, rather it shows the garbage collector memory)
	**/
	public var memoryMegas(get, never):Float;

	@:noCompletion private var times:Array<Float>;
	private var bgSprite:Sprite;

	public function new(x:Float = 10, y:Float = 10, color:Int = 0x000000)
	{
		super();

		this.x = x + 6;
		this.y = y + 4;

		currentFPS = 0;
		selectable = false;
		mouseEnabled = false;
		defaultTextFormat = new TextFormat("_sans", 14, color);
		autoSize = LEFT;
		multiline = true;
		text = "FPS: ";

		times = [];

		bgSprite = new Sprite();
		bgSprite.mouseEnabled = false;
		bgSprite.mouseChildren = false;

		addEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		addEventListener(Event.REMOVED_FROM_STAGE, onRemovedFromStage);
	}

	private function onAddedToStage(e:Event):Void
	{
		if (parent != null && !parent.contains(bgSprite))
		{
			var idx:Int = parent.getChildIndex(this);
			parent.addChildAt(bgSprite, idx);
		}
		updateText();
	}

	private function onRemovedFromStage(e:Event):Void
	{
		if (bgSprite.parent != null)
		{
			bgSprite.parent.removeChild(bgSprite);
		}
	}

	var deltaTimeout:Float = 0.0;

	// Event Handlers
	private override function __enterFrame(deltaTime:Float):Void
	{
		final now:Float = haxe.Timer.stamp() * 1000;
		times.push(now);
		while (times[0] < now - 1000) times.shift();
		// prevents the overlay from updating every frame, why would you need to anyways @crowplexus
		if (deltaTimeout < 50) {
			deltaTimeout += deltaTime;
			return;
		}

		currentFPS = times.length < FlxG.updateFramerate ? times.length : FlxG.updateFramerate;		
		updateText();
		deltaTimeout = 0.0;
	}

	public dynamic function updateText():Void { // so people can override it in hscript
		text = 'FPS: ${currentFPS}'
		+ '\nMemory: ${flixel.util.FlxStringUtil.formatBytes(memoryMegas)}';

		textColor = 0xFFFFFFFF;
		if (currentFPS < FlxG.drawFramerate * 0.5)
			textColor = 0xFFFF0000;

		bgSprite.x = this.x;
		bgSprite.y = this.y;
		bgSprite.visible = this.visible;
		bgSprite.graphics.clear();
		if (visible && text.length > 0) {
			var padX:Float = 6;
			var padY:Float = 4;

			bgSprite.graphics.beginFill(0x000000, 0.5);
			bgSprite.graphics.drawRoundRect(-padX, -padY, textWidth + (padX * 2), textHeight + (padY * 2), 8, 8);
			bgSprite.graphics.endFill();
		}
	}

	inline function get_memoryMegas():Float
		return cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_USAGE);
}