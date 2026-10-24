package flxanimate.internal.elements;

import flxanimate.internal.elements.AtlasInstance;
import flixel.util.FlxDestroyUtil;

extern abstract BakedFramesVector(Array<AtlasInstance>)
{
	public inline function new(length:Int)
	{
		#if cpp
		this = cpp.NativeArray.create(length);
		#else
		this = [];
		for (i in 0...length)
			this.push(null);
		#end
	}

	public inline function isFull():Bool
	{
		return this.indexOf(null) == -1;
	}

	public inline function setNull(index:Int):Void
	{
		var frame = get(index);
		if (frame == null)
			return;

		if (frame.frame != null)
		{
			frame.frame.parent = FlxDestroyUtil.destroy(frame.frame.parent);
			frame.frame = FlxDestroyUtil.destroy(frame.frame);
		}

		set(index, FlxDestroyUtil.destroy(frame));
	}

	public inline function dispose():Void
	{
		for (i in 0...this.length)
			setNull(i);
	}

	public inline function findFrame(index:Int):Null<AtlasInstance>
	{
		final max:Int = this.length - 1;
		final lowerBound:Int = (index < 0) ? 0 : index;
		return get((lowerBound > max) ? max : lowerBound);
	}

	@:arrayAccess
	public inline function get(index:Int):AtlasInstance
		return #if cpp cpp.NativeArray.unsafeGet(this, index) #else this[index] #end;

	@:arrayAccess
	public inline function set(index:Int, value:AtlasInstance):AtlasInstance
		return #if cpp cpp.NativeArray.unsafeSet(this, index, value) #else this[index] = value #end;
}
