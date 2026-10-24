package flxanimate;

import flxanimate.FlxAnimateController.FlxAnimateAnimation;
import flxanimate.FlxAnimateFrames.FlxAnimateSettings;
import flxanimate.internal.Frame;
import flxanimate.internal.Timeline;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.graphics.frames.FlxFrame;
import flixel.graphics.frames.FlxFramesCollection;
import flixel.math.FlxAngle;
import flixel.math.FlxMatrix;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import flixel.system.FlxAssets.FlxGraphicAsset;
import flixel.util.FlxDestroyUtil;
import haxe.io.Path;
import openfl.display.BitmapData;
import openfl.geom.Matrix;

using flixel.util.FlxColorTransformUtil;

#if FLX_DEBUG
import flixel.FlxBasic;
#end

typedef Settings = {
	?FrameRate:Float,
	?Reversed:Bool,
	?OnComplete:Void->Void,
	?ShowPivot:Bool,
	?Antialiasing:Bool,
	?ScrollFactor:FlxPoint,
	?Offset:FlxPoint,
}

/**
 * Fuck you, Adobe.
 */
class FlxAnimate extends FlxSprite
{
	/**
	 * Whether to draw the hitboxes of limbs in a Texture Atlas animation.
	 */
	public static var drawDebugLimbs:Bool = false;

	/**
	 * Change the skew of your sprite's graphic.
	 */
	public var skew(default, null):FlxPoint;

	/**
	 * The matrix to use for rendering if `matrixExposed` is true.
	 */
	public var transformMatrix(default, null):FlxMatrix;

	/**
	 * Whether to draw the matrix exposed with `transformMatrix`.
	 */
	public var matrixExposed:Bool = false;

	/**
	 * Class that handles adding and playing animations on this sprite.
	 * Can be interchanged or act as a replacement of ``animation``.
	 * Only exists as a way to access missing add animation functions for Texture Atlas.
	 */
	public var anim(default, set):FlxAnimateController = null;

	/**
	 * Class that contains all the animation data for a Texture Atlas.
	 * Can be used to get symbol items, timelines, etc.
	 */
	public var library(default, null):FlxAnimateFrames;

	/**
	 * Whether the sprite is currently handling a Texture Atlas animation or not.
	 */
	public var isAnimate(default, null):Bool = false;

	/**
	 * Current ``Timeline`` object being rendered from a Texture Atlas animation.
	 */
	public var timeline(default, null):Timeline;

	/**
	 * Whether to apply the stage matrix of the Texture Atlas.
	 * It also makes the sprite render with the bounds from Animate.
	 * 
	 * Take note that these bounds may not be accurate to flixel positions.
	 */
	public var applyStageMatrix(default, set):Bool = false;

	/**
	 * Wether to apply the stage matrix of the Texture Atlas before or after FlxSprite calculations.
	 * Changes the behaviour of a sprite in relation to the position, scale and rotation of the matrix.
	 * 
	 * When set to ``false`` the stage matrix will apply before other FlxSprite matrix calculations,
	 * as if the symbol was contained inside of the sprite.
	 * 
	 * When set to ``true`` the stage matrix will apply after FlxSprite matrix calculations,
	 * as if the sprite was contained inside of the symbol.
	 */
	public var postStageMatrixApply:Bool = false;

	public var showPivot(default, set):Bool = false;
	function set_showPivot(v:Bool) { return showPivot = v; }

	/**
	 * Creates a `FlxAnimate` at a specified position with a specified one-frame graphic or Texture Atlas path.
	 * If none is provided, a 16x16 image of the HaxeFlixel logo is used.
	 *
	 * @param   x               The initial X position of the sprite.
	 * @param   y               The initial Y position of the sprite.
	 * @param   simpleGraphic   (OPTIONAL) The graphic or Texture Atlas you want to display.
	 * @param	settings		(OPTIONAL) The settings used to load the Texture Atlas from ``simpleGraphic``.
	 *
	 */
	public function new(?x:Float = 0, ?y:Float = 0, ?simpleGraphic:FlxGraphicAsset, ?settings:Dynamic)
	{
		var loadedAnimateAtlas:Bool = false;
		if (simpleGraphic != null && simpleGraphic is String)
		{
			if (Path.extension(simpleGraphic).length == 0)
				loadedAnimateAtlas = true;
		}

		super(x, y, loadedAnimateAtlas ? null : simpleGraphic);

		if (loadedAnimateAtlas)
			frames = FlxAnimateFrames.fromAnimate(simpleGraphic, null, null, null, false, null);

		if (settings != null)
		{
			var stdSettings:Settings = cast settings;
			if (stdSettings.Antialiasing != null) antialiasing = stdSettings.Antialiasing;
			if (stdSettings.FrameRate != null) {
				// framerate setter doesn't exist on FlxAnimateController, store for later use
			}
			if (stdSettings.ShowPivot != null) showPivot = stdSettings.ShowPivot;
			if (stdSettings.ScrollFactor != null) scrollFactor = stdSettings.ScrollFactor;
			if (stdSettings.Offset != null) offset = stdSettings.Offset;
		}
	}

	override function initVars()
	{
		super.initVars();
		anim = new FlxAnimateController(this);
		skew = new FlxPoint();
		transformMatrix = new FlxMatrix();
		animation = anim;
	}

	override function set_frames(frames:FlxFramesCollection):FlxFramesCollection
	{
		isAnimate = (frames != null) && (frames is FlxAnimateFrames);

		var resultFrames = super.set_frames(frames);

		if (isAnimate)
		{
			library = cast frames;
			timeline = library.timeline;
			final curApplyStageMatrix:Bool = this.applyStageMatrix;
			set_applyStageMatrix(curApplyStageMatrix); // Update timeline bounds
			resetHelpers();
		}
		else
		{
			library = null;
			timeline = null;
		}

		return resultFrames;
	}

	override function draw():Void
	{
		if (!isAnimate)
		{
			super.draw();
			return;
		}

		if (alpha <= 0.0 || Math.abs(scale.x) <= 0.0 || Math.abs(scale.y) <= 0.0)
			return;

		for (camera in #if (flixel >= "5.7.0") this.getCamerasLegacy() #else this.cameras #end)
		{
			if (!camera.visible || !camera.exists || !isOnScreen(camera))
				continue;

			drawAnimate(camera);

			#if FLX_DEBUG
			FlxBasic.visibleCount++;
			#end
		}

		#if FLX_DEBUG
		if (FlxG.debugger.drawDebug)
			drawDebug();
		#end
	}

	function drawAnimate(camera:FlxCamera):Void
	{
		final matrix = _matrix;
		matrix.identity();

		@:privateAccess
		var bounds = timeline._bounds;
		matrix.translate(-bounds.x, -bounds.y);

		prepareAnimateMatrix(matrix, camera, bounds);

		timeline.currentFrame = animation.frameIndex;

		timeline.draw(camera, matrix, colorTransform, blend, antialiasing);
	}

	function prepareAnimateMatrix(matrix:FlxMatrix, camera:FlxCamera, bounds:FlxRect):Void
	{
		if (checkFlipX())
		{
			matrix.scale(-1, 1);
			matrix.translate(bounds.width, 0);
		}

		if (checkFlipY())
		{
			matrix.scale(1, -1);
			matrix.translate(0, bounds.height);
		}

		prepareDrawMatrix(matrix, camera);
	}

	// I dont think theres a way to override the matrix without needing to do this lol
	#if (flixel >= "6.1.0")
	override function drawFrameComplex(frame:FlxFrame, camera:FlxCamera):Void
	#else
	override function drawComplex(camera:FlxCamera):Void
	#end
	{
		#if (flixel < "6.1.0") final frame = this._frame; #end
		final matrix = this._matrix;

		frame.prepareMatrix(matrix, FlxFrameAngle.ANGLE_0, checkFlipX(), checkFlipY());
		prepareDrawMatrix(matrix, camera);

		camera.drawPixels(frame, framePixels, matrix, colorTransform, blend, antialiasing, shader);
	}

	function prepareDrawMatrix(matrix:FlxMatrix, camera:FlxCamera):Void
	{
		final doStageMatrix:Bool = (isAnimate && applyStageMatrix);

		if (doStageMatrix)
		{
			if (postStageMatrixApply)
			{
				matrix.translate(timeline._bounds.x, timeline._bounds.y);
			}
			else
			{
				matrix.concat(library.matrix);
				matrix.translate(timeline._bounds.x * library.matrix.a, timeline._bounds.y * library.matrix.d);
			}
		}

		matrix.translate(-origin.x, -origin.y);
		
		if (frameOffsetAngle != null && frameOffsetAngle != angle)
		{
			var angleOff = (frameOffsetAngle - angle) * FlxAngle.TO_RAD;
			var cos = Math.cos(angleOff), sin = Math.sin(angleOff);
			// cos doesnt need to be negated
			matrix.rotateWithTrig(cos, -sin);
			matrix.translate(-frameOffset.x, -frameOffset.y);
			matrix.rotateWithTrig(cos, sin);
		}
		else
			matrix.translate(-frameOffset.x, -frameOffset.y);

		matrix.scale(scale.x, scale.y);

		if (matrixExposed) matrix.concat(transformMatrix);
		else {
			//if (bakedRotationAngle <= 0) {
				if (angle != 0)
				{
					updateTrig();
					matrix.rotateWithTrig(_cosAngle, _sinAngle);
				}
			//}
			if (skew.x != 0 || skew.y != 0)
			{
				updateSkew();
				matrix.concat(_skewMatrix);
			}
		}

		if (doStageMatrix && postStageMatrixApply)
		{
			matrix.concat(library.matrix);
		}

		getScreenPosition(_point, camera).subtractPoint(offset).addPoint(origin);
		matrix.translate(_point.x, _point.y);

		if (isPixelPerfectRender(camera))
			preparePixelPerfectMatrix(matrix);

		doAdditionalMatrixStuff(matrix, camera);
	}

	function preparePixelPerfectMatrix(matrix:FlxMatrix):Void
	{
		matrix.tx = Math.floor(matrix.tx);
		matrix.ty = Math.floor(matrix.ty);
	}

	function doAdditionalMatrixStuff(matrix:FlxMatrix, camera:FlxCamera):Void
	{
	}

	// semi stolen from FlxSkewedSprite
	static var _skewMatrix:FlxMatrix = new FlxMatrix();

	private inline function updateSkew():Void
	{
		_skewMatrix.setTo(1, Math.tan(skew.y * FlxAngle.TO_RAD), Math.tan(skew.x * FlxAngle.TO_RAD), 1, 0, 0);
	}

	private inline function set_applyStageMatrix(v:Bool):Bool
	{
		this.applyStageMatrix = v;

		// Like resetFrame() but for animate
		if (this.isAnimate)
			anim.updateTimelineBounds();

		return v;
	}

	#if (flixel >= "5.4.0")
	override function get_numFrames():Int
	{
		if (!isAnimate)
			return super.get_numFrames();

		@:privateAccess
		{
			if (animation._curAnim != null)
				return cast(animation._curAnim, FlxAnimateAnimation).timeline.frameCount;
		}

		return 0;
	}
	#end

	private function set_anim(newController:FlxAnimateController):FlxAnimateController
	{
		anim = newController;
		animation = anim;
		return newController;
	}

	override function updateFramePixels():BitmapData
	{
		if (!isAnimate)
			return super.updateFramePixels();

		if (timeline == null || !dirty)
			return framePixels;

		dirty = false;
		return framePixels;
	}

	#if (flixel >= "5.0.0")
	override function getScreenBounds(?rect:FlxRect, ?camera:FlxCamera):FlxRect
	{
		if (rect == null)
			rect = FlxRect.get();

		if (camera == null)
			camera = #if (flixel >= "6.0.0") getDefaultCamera() #else FlxG.camera #end;

		rect.set(0.0, 0.0, frameWidth, frameHeight);

		final matrix = this._matrix;
		matrix.identity();

		isAnimate ? prepareAnimateMatrix(matrix, camera, timeline._bounds) : prepareDrawMatrix(matrix, camera);

		Timeline.applyMatrixToRect(rect, matrix);

		return rect;
	}
	#end

	function getAnimateOrigin(?result:FlxPoint):FlxPoint
	{
		result ??= FlxPoint.get();
		result.set();

		if (isAnimate && applyStageMatrix)
		{
			var matrix = library.matrix;
			result.add(matrix.tx, matrix.ty);
			result.add(timeline._bounds.x * matrix.a, timeline._bounds.y * matrix.d);
		}

		return result;
	}

	override function destroy():Void
	{
		super.destroy();
		anim = FlxDestroyUtil.destroy(anim);
		library = null;
		timeline = null;
		skew = FlxDestroyUtil.put(skew);
		transformMatrix = null;
	}
}
