package flxanimate.internal.elements;

import flxanimate.FlxAnimateJson;
import flxanimate.internal.elements.BakedFramesVector;
import flxanimate.internal.elements.Element;
import flxanimate.internal.filters.Blend;
import flixel.FlxCamera;
import flixel.math.FlxMath;
import flixel.math.FlxMatrix;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import flixel.system.FlxAssets.FlxShader;
import flixel.util.FlxColor;
import flixel.util.FlxDestroyUtil;
import openfl.display.BlendMode;
import openfl.display.BitmapData;
import openfl.display3D.Context3DWrapMode;
import openfl.display3D.Context3DCompareMode;
import openfl.filters.BlurFilter;
import openfl.geom.ColorTransform;
import openfl.geom.Point;

using flixel.util.FlxColorTransformUtil;

class SymbolInstance extends AnimateElement<SymbolInstanceJson>
{
	public var libraryItem:SymbolItem;
	public var blend:BlendMode;
	public var firstFrame:Int;
	public var lastFrame:Int;
	public var loopType:LoopType;
	public var symbolName(get, never):String;
	public var transformationPoint:FlxPoint;

	var isColored:Bool;
	var transform:ColorTransform;
	var _transform:ColorTransform;

	var _filters:Array<openfl.filters.BitmapFilter>;
	var _hasFilters:Bool;
	var _bakedFrames:BakedFramesVector;
	var _dirty:Bool;
	var _filterQuality:Int;

	public function new(?data:SymbolInstanceJson, ?parent:FlxAnimateFrames, ?frame:Frame)
	{
		super(data, parent, frame);
		this.elementType = GRAPHIC;

		_filters = null;
		_hasFilters = false;
		_bakedFrames = null;
		_dirty = true;
		_filterQuality = 1;

		if (data == null)
			return;

		this.libraryItem = parent.getSymbol(data.SN, data.BM);
		this.matrix = data.MX.toMatrix();
		this.firstFrame = data.FF;
		this.lastFrame = data.LF;
		this.isColored = false;

		this.loopType = switch (data.LP)
		{
			case "PO" | "playonce": LoopType.PLAY_ONCE;
			case "SF" | "singleframe": LoopType.SINGLE_FRAME;
			default: LoopType.LOOP;
		}

		final trp:Null<PointJson> = data.TRP;
		this.transformationPoint = FlxPoint.get(trp?.x ?? 0.0, trp?.y ?? 0.0);

		if (libraryItem == null)
			visible = false;

		var color = data.C;
		if (color != null)
		{
			switch (color.M)
			{
				case "AD" | "Advanced":
					setColorTransform(color.RM, color.GM, color.BM, color.AM, color.RO, color.GO, color.BO, color.AO);
				case "CA" | "Alpha":
					setColorTransform(1.0, 1.0, 1.0, color.AM, 0.0, 0.0, 0.0, 0.0);
				case "CBRT" | "Brightness":
					var brightness = color.BRT;
					var colorMult = 1.0 - Math.abs(brightness);
					var colorOff = brightness >= 0.0 ? brightness * 255.0 : 0.0;
					setColorTransform(colorMult, colorMult, colorMult, 1.0, colorOff, colorOff, colorOff, 0.0);
				case "T" | "Tint":
					var tint:FlxColor = FlxColor.fromString(color.TC);
					var tintMult:Float = color.TM;
					var mult:Float = 1.0 - tintMult;
					setColorTransform(mult, mult, mult, 1.0, tint.red * tintMult, tint.green * tintMult, tint.blue * tintMult, 0.0);
			}
		}

		var jsonFilters = data.F;
		if (jsonFilters != null && jsonFilters.length > 0)
		{
			var filters:Array<openfl.filters.BitmapFilter> = [];
			for (filter in jsonFilters)
			{
				var bmpFilter:Null<openfl.filters.BitmapFilter> = filter.toBitmapFilter();
				if (bmpFilter != null)
					filters.push(bmpFilter);
			}

			if (filters.length > 0)
			{
				_filters = filters;
				_hasFilters = true;
			}
		}
	}

	public extern overload inline function setColorTransform(rMult:Float = 1, gMult:Float = 1, bMult:Float = 1, aMult:Float = 1, rOffset:Float = 0,
			gOffset:Float = 0, bOffset:Float = 0, aOffset:Float = 0):Void
	{
		_setColorTransform(rMult, gMult, bMult, aMult, rOffset, gOffset, bOffset, aOffset);
	}

	public extern overload inline function setColorTransform(color:FlxColor):Void
	{
		_setColorTransform(color.redFloat, color.greenFloat, color.blueFloat, 1, 0, 0, 0, 0);
	}

	/**
	 * Returns the timeline frame index needed to be rendered at a specific frame, while taking loop types into consideration.
	 * @param index 		Index of the timeline to render.
	 * @param frameIndex 	Optional, relative frame index of the current keyframe the symbol instance is stored at.
	 * @return				Found frame index for rendering at a specific frame.
	 */
	public function getFrameIndex(index:Int, frameIndex:Int = 0):Int
	{
		frameIndex = firstFrame + (index - frameIndex);

		final lastIndex:Int = libraryItem.timeline.frameCount - 1;
		final hasLastFrame:Bool = (lastFrame > -1);
		final doWrap:Bool = hasLastFrame && (lastFrame < firstFrame);

		final length:Int = (doWrap ? lastIndex : (hasLastFrame ? FlxMath.minInt(lastFrame, lastIndex) : lastIndex)) - firstFrame + 1;
		final totalLength:Int = doWrap ? length + (lastFrame + 1) : length;

		switch (loopType)
		{
			case LoopType.LOOP:
				if (doWrap)
				{
					frameIndex = ((frameIndex - firstFrame) % totalLength + totalLength) % totalLength;
				}
				else
				{
					if (hasLastFrame)
						return FlxMath.wrap(frameIndex, firstFrame, FlxMath.minInt(lastFrame, lastIndex));

					return FlxMath.wrap(frameIndex, 0, lastIndex);
				}

			case LoopType.PLAY_ONCE:
				frameIndex = FlxMath.minInt((frameIndex - firstFrame), totalLength - 1);

			case LoopType.SINGLE_FRAME:
				return firstFrame;
		}

		if (frameIndex < length)
			return firstFrame + frameIndex;

		if (doWrap)
			return (frameIndex - length);

		return -1 + (frameIndex - length);
	}

	public function isSimpleSymbol():Bool
	{
		var timeline = libraryItem.timeline;

		if (timeline.frameCount == 1)
			return true;

		if (loopType == SINGLE_FRAME)
			return true;

		return false;
	}

	var _tmpMatrix:FlxMatrix = new FlxMatrix();

	override function getBounds(frameIndex:Int, ?rect:FlxRect, ?matrix:FlxMatrix, ?includeFilters:Bool = true, ?useCachedBounds:Bool = false):FlxRect
	{
		if (libraryItem != null && libraryItem.timeline.parent.existsSymbol(symbolName))
			libraryItem = libraryItem.timeline.parent.getSymbol(symbolName);

		var targetMatrix:FlxMatrix;
		if (matrix != null)
		{
			_tmpMatrix.copyFrom(this.matrix);
			_tmpMatrix.concat(matrix);
			targetMatrix = _tmpMatrix;
		}
		else
		{
			targetMatrix = this.matrix;
		}

		return libraryItem.timeline.getBounds(getFrameIndex(frameIndex, 0), null, rect, targetMatrix, includeFilters, useCachedBounds);
	}

	override function draw(camera:FlxCamera, index:Int, frameIndex:Int, parentMatrix:FlxMatrix, ?transform:ColorTransform, ?blend:BlendMode,
			?antialiasing:Bool, ?shader:FlxShader, ?wrapMode:Context3DWrapMode, ?depthCompareMode:Context3DCompareMode):Void
	{
		if (isColored)
		{
			var t = this.transform;

			_transform.redMultiplier = t.redMultiplier;
			_transform.greenMultiplier = t.greenMultiplier;
			_transform.blueMultiplier = t.blueMultiplier;
			_transform.alphaMultiplier = t.alphaMultiplier;

			_transform.redOffset = t.redOffset;
			_transform.greenOffset = t.greenOffset;
			_transform.blueOffset = t.blueOffset;
			_transform.alphaOffset = t.alphaOffset;

			if (transform != null)
				_transform.concat(transform);

			transform = _transform;

			if (transform.alphaMultiplier <= 0)
				return;
		}

		var b = Blend.resolve(this.blend, blend);
		_drawTimeline(camera, index, frameIndex, parentMatrix, transform, b, antialiasing, shader, wrapMode, depthCompareMode);
	}

	function _drawTimeline(camera:FlxCamera, index:Int, frameIndex:Int, parentMatrix:FlxMatrix, transform:Null<ColorTransform>, blend:Null<BlendMode>,
			antialiasing:Null<Bool>, shader:Null<FlxShader>, wrapMode:Null<Context3DWrapMode>, depthCompareMode:Null<Context3DCompareMode>)
	{
		var targetFrameIndex = getFrameIndex(index, frameIndex);

		if (_hasFilters)
		{
			if (_dirty || _bakedFrames == null)
				_bakeFilters(targetFrameIndex);

			if (_bakedFrames != null)
			{
				var bakedFrame = _bakedFrames.findFrame(targetFrameIndex);
				if (bakedFrame != null)
				{
					_mat.copyFrom(matrix);
					_mat.concat(parentMatrix);
					if (bakedFrame.visible)
						bakedFrame.draw(camera, 0, 0, _mat, transform, blend, antialiasing, shader, wrapMode, depthCompareMode);
					return;
				}
			}
		}

		_mat.copyFrom(matrix);
		_mat.concat(parentMatrix);
		libraryItem.timeline.currentFrame = targetFrameIndex;
		libraryItem.timeline.draw(camera, _mat, transform, blend, antialiasing, shader, wrapMode, depthCompareMode);
	}

	function _bakeFilters(frameIndex:Int):Void
	{
		if (_bakedFrames == null)
			_bakedFrames = new BakedFramesVector(libraryItem.timeline.frameCount);

		if (_bakedFrames[frameIndex] != null)
			return;

		var bounds = libraryItem.timeline.getBounds(frameIndex);
		if (bounds == null || bounds.isEmpty)
			return;

		var padding:Float = 40;
		for (filter in _filters)
		{
			if (filter is BlurFilter)
			{
				var blur:BlurFilter = cast filter;
				padding = Math.max(padding, Math.max(blur.blurX, blur.blurY) * 2);
			}
		}

		var w = Math.ceil(bounds.width + padding * 2);
		var h = Math.ceil(bounds.height + padding * 2);

		if (w <= 0 || h <= 0)
			return;

		var bmp = new BitmapData(w, h, true, 0);

		var cam = new FlxCamera(0, 0, w, h, 1);
		cam.bgColor = 0;

		libraryItem.timeline.currentFrame = frameIndex;

		var drawMatrix = new FlxMatrix();
		drawMatrix.translate(-bounds.x + padding, -bounds.y + padding);

		libraryItem.timeline.draw(cam, drawMatrix, null, null, false, null, null, null);

		#if !flash
		if (cam.canvas != null)
		{
			var gfx = cam.canvas.graphics;
			if (gfx != null)
			{
				try
				{
					var sprite = new openfl.display.Sprite();
					sprite.graphics.copyFrom(gfx);
					var boundsRect = sprite.getBounds(sprite);
					if (boundsRect != null && boundsRect.width > 0 && boundsRect.height > 0)
					{
						bmp.draw(sprite);
					}
				}
				catch (e:Dynamic) {}
			}
		}
		#end

		for (filter in _filters)
		{
			if (filter is BlurFilter)
			{
				var blur:BlurFilter = cast filter.clone();
				blur.blurX *= 0.5;
				blur.blurY *= 0.5;
				bmp.applyFilter(bmp, bmp.rect, new Point(0, 0), blur);
			}
		}

		cam.destroy();

		var graphic = flixel.graphics.FlxGraphic.fromBitmapData(bmp, false, null, false);
		graphic.persist = true;
		graphic.destroyOnNoUse = false;
		var frame = graphic.imageFrame.frame;
		if (frame == null)
			return;

		var element = new AtlasInstance();
		element.frame = frame;
		element.matrix = new FlxMatrix(1, 0, 0, 1, bounds.x - padding, bounds.y - padding);
		element.parentFrame = parentFrame;

		_bakedFrames[frameIndex] = element;

		if (_dirty && _bakedFrames.isFull())
			_dirty = false;
	}

	function _setColorTransform(rMult:Float, gMult:Float, bMult:Float, aMult:Float, rOffset:Float, gOffset:Float, bOffset:Float, aOffset:Float)
	{
		if (transform == null)
			transform = new ColorTransform();
		if (_transform == null)
			_transform = new ColorTransform();

		transform.redMultiplier = rMult;
		transform.greenMultiplier = gMult;
		transform.blueMultiplier = bMult;
		transform.alphaMultiplier = aMult;

		transform.redOffset = rOffset;
		transform.greenOffset = gOffset;
		transform.blueOffset = bOffset;
		transform.alphaOffset = aOffset;

		isColored = (transform.hasRGBAMultipliers() || transform.hasRGBAOffsets());
	}

	inline function get_symbolName():String
	{
		return libraryItem?.name;
	}

	override function destroy()
	{
		super.destroy();
		transformationPoint = FlxDestroyUtil.put(transformationPoint);
		libraryItem = null;
		transform = null;
		_transform = null;
		_tmpMatrix = null;
		_filters = null;

		if (_bakedFrames != null)
		{
			_bakedFrames.dispose();
			_bakedFrames = null;
		}
	}

	public function toString():String
	{
		return '{name: ${libraryItem?.name}, matrix: $matrix}';
	}
}

enum abstract LoopType(Int) to Int
{
	var LOOP;
	var PLAY_ONCE;
	var SINGLE_FRAME;

	public function toString():String
	{
		return switch (cast this : LoopType)
		{
			case LOOP: "loop";
			case PLAY_ONCE: "play_once";
			case SINGLE_FRAME: "single_frame";
		}
	}
}
