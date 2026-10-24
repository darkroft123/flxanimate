package flxanimate.internal.filters;

import openfl.display.BlendMode;

class Blend
{
	public static function resolve(?blend:BlendMode, ?drawBlend:BlendMode):Null<BlendMode>
	{
		if (blend == null || blend == NORMAL)
			return drawBlend;
		return blend;
	}
}
