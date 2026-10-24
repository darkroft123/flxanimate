package flxanimate.internal;

import flxanimate.internal.elements.Element.ElementType;
import flxanimate.internal.elements.SymbolInstance;
import flixel.FlxG;
import flixel.math.FlxMatrix;
import flixel.math.FlxPoint;
import flixel.util.FlxDestroyUtil;

class SymbolItem implements IFlxDestroyable
{
	public var name:String;
	public var timeline:Timeline;

	public function new(timeline:Timeline)
	{
		this.timeline = timeline;
		this.timeline.libraryItem = this;
		this.name = timeline.name;

		@:privateAccess {
			if (timeline?.parent?._settings?.onSymbolCreate != null)
				timeline.parent._settings.onSymbolCreate(this);
		}
	}

	public function destroy():Void
	{
		timeline = FlxDestroyUtil.destroy(timeline);
	}

	public function toString():String
	{
		return '{name: $name}';
	}

	/**
	 * Creates an instance of the symbol item object.
	 *
	 * @param type 	Optional, type of symbol instance to create (``GRAPHIC``, ``MOVIECLIP``, ``BUTTON``).
	 * @return		A new symbol instance of the library symbol item.
	 */
	@:access(flxanimate.internal.elements.SymbolInstance)
	public function createInstance(?type:ElementType = GRAPHIC):Null<SymbolInstance>
	{
		var instance:SymbolInstance = new SymbolInstance();

		instance.libraryItem = this;
		instance.matrix = new FlxMatrix();
		instance.transformationPoint = FlxPoint.get();
		instance.loopType = LOOP;
		instance.firstFrame = 0;
		instance.setColorTransform(1, 1, 1, 1, 0, 0, 0, 0);
		return instance;
	}

	/**
	 * Creates a duplicated copy of the symbol item object.
	 * Clones everything down to the timeline, layers, elements, etc.
	 * Also adds it to the library of the texture atlas it comes from.
	 *
	 * @param name 	Optional, new name of the duplicated item.
	 * @return		A new ``SymbolItem`` copy of the library symbol item.
	 */
	/*public function duplicate(?name:String):SymbolItem
		{
			if (name == null)
			{
				name = this.name;
				while (timeline.parent.existsSymbol(name))
					name += " copy";
			}

			var copyItem = new SymbolItem(timeline.clone());
			copyItem.name = name;
			copyItem.timeline.libraryItem = copyItem;
			copyItem.timeline.parent.setSymbol(null, copyItem);

			return copyItem;
	}*/
}
