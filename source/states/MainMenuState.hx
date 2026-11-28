package states;

import flixel.effects.FlxFlicker;
import flixel.util.FlxSpriteUtil;
import lime.app.Application;
import states.editors.MasterEditorMenu;
import options.OptionsState;

// Mantido só por compatibilidade com o resto da engine (o menu novo não usa colunas)
enum MainMenuColumn {
	LEFT;
	CENTER;
	RIGHT;
}

class MainMenuState extends MusicBeatState
{
	public static var psychEngineVersion:String = '1.0.4'; // This is also used for Discord RPC
	public static var curSelected:Int = 0;
	public static var curColumn:MainMenuColumn = CENTER; // não usado, mantido por compatibilidade
	var allowMouse:Bool = true; //Turn this off to block mouse movement in menus

	var menuItems:FlxTypedGroup<FlxSprite>;

	// ===== CONFIGURAÇÕES FÁCEIS DE MEXER =====
	// Botões, de cima para baixo. O nome tem que bater com o atlas: placas/menuPlay, placas/menuOptions, placas/menuCredits
	var optionShit:Array<String> = ['play', 'options', 'credits'];

	// Centro de cada placa (x, y), na mesma ordem do optionShit. Base: tela 1280x720 do print
	var plateCenters:Array<Array<Float>> = [
		[255, 166], // play
		[206, 328], // options
		[260, 490]  // credits
	];

	var plateFps:Int = 6;  // velocidade da animação das placas (são 2 frames cada)
	var logoFps:Int = 4;   // velocidade da animação do logo (2 frames)
	var charFps:Int = 12;  // velocidade da dança do boneco (10 frames)
	var charScale:Float = 0.4; // o boneco original tem 1246px de altura, então reduz pra caber na tela
	// =========================================

	var flash:FlxSprite;

	static var showOutdatedWarning:Bool = true;
	override function create()
	{
		super.create();

		#if MODS_ALLOWED
		Mods.pushGlobalMods();
		#end
		Mods.loadTopMod();

		#if DISCORD_ALLOWED
		// Updating Discord Rich Presence
		DiscordClient.changePresence("In the Menus", null);
		#end

		persistentUpdate = persistentDraw = true;

		// Fundo branco do conceito
		var bg:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.WHITE);
		bg.scrollFactor.set();
		add(bg);

		// Piscada rosa ao confirmar (o antigo "magenta")
		flash = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, 0xFFfd719b);
		flash.scrollFactor.set();
		flash.visible = false;
		add(flash);

		// Sombra do boneco
		var shadow:FlxSprite = new FlxSprite(765, 600).makeGraphic(355, 85, FlxColor.TRANSPARENT, true);
		FlxSpriteUtil.drawEllipse(shadow, 0, 0, 355, 85, 0xFF6E6E6E);
		shadow.antialiasing = ClientPrefs.data.antialiasing;
		shadow.scrollFactor.set();
		add(shadow);

		// Corda: fica ATRÁS das placas (é adicionada antes do menuItems)
		var rope:FlxSprite = new FlxSprite(108, -125).loadGraphic(Paths.image('placas/corda'));
		rope.antialiasing = ClientPrefs.data.antialiasing;
		rope.scrollFactor.set();
		add(rope);

		// Placas
		menuItems = new FlxTypedGroup<FlxSprite>();
		add(menuItems);

		for (num => option in optionShit)
			createMenuItem(option, plateCenters[num][0], plateCenters[num][1]);

		// Logo
		var logo:FlxSprite = new FlxSprite(162, 38);
		logo.frames = Paths.getSparrowAtlas('placas/menuLogo');
		logo.animation.addByPrefix('idle', 'logo', logoFps, true);
		logo.animation.play('idle');
		logo.antialiasing = ClientPrefs.data.antialiasing;
		logo.scrollFactor.set();
		add(logo);

		// Boneco dançando
		var char:FlxSprite = new FlxSprite(855, 172);
		char.frames = Paths.getSparrowAtlas('characters/nerifai_dancing');
		char.animation.addByPrefix('dance', 'dance', charFps, true);
		char.animation.play('dance');
		char.scale.set(charScale, charScale);
		char.updateHitbox();
		char.antialiasing = ClientPrefs.data.antialiasing;
		char.scrollFactor.set();
		add(char);

		var psychVer:FlxText = new FlxText(12, FlxG.height - 44, 0, "Psych Engine v" + psychEngineVersion, 12);
		psychVer.scrollFactor.set();
		psychVer.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.BLACK, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.WHITE);
		add(psychVer);
		var fnfVer:FlxText = new FlxText(12, FlxG.height - 24, 0, "Friday Night Funkin' v" + Application.current.meta.get('version'), 12);
		fnfVer.scrollFactor.set();
		fnfVer.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.BLACK, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.WHITE);
		add(fnfVer);
		changeItem();

		#if ACHIEVEMENTS_ALLOWED
		// Unlocks "Freaky on a Friday Night" achievement if it's a Friday and between 18:00 PM and 23:59 PM
		var leDate = Date.now();
		if (leDate.getDay() == 5 && leDate.getHours() >= 18)
			Achievements.unlock('friday_night_play');

		#if MODS_ALLOWED
		Achievements.reloadList();
		#end
		#end

		#if CHECK_FOR_UPDATES
		if (showOutdatedWarning && ClientPrefs.data.checkForUpdates && substates.OutdatedSubState.updateVersion != psychEngineVersion) {
			persistentUpdate = false;
			showOutdatedWarning = false;
			openSubState(new substates.OutdatedSubState());
		}
		#end
	}

	// x e y aqui são o CENTRO da placa parada (idle).
	// Atlas: 'play0000/0001' = parada (cinza) | 'playPressed0000/0001' = selecionada (branca, maior)
	function createMenuItem(name:String, centerX:Float, centerY:Float):FlxSprite
	{
		var menuItem:FlxSprite = new FlxSprite();
		menuItem.frames = Paths.getSparrowAtlas('placas/menu' + name.charAt(0).toUpperCase() + name.substr(1));
		// addByIndices (e não addByPrefix) no idle, senão o prefixo "play" também pegaria os frames "playPressed"
		menuItem.animation.addByIndices('idle', name, [0, 1], '', plateFps, true);
		menuItem.animation.addByPrefix('selected', name + 'Pressed', plateFps, true);
		menuItem.animation.play('idle');
		menuItem.updateHitbox();
		menuItem.x = centerX - menuItem.width / 2;
		menuItem.y = centerY - menuItem.height / 2;

		menuItem.antialiasing = ClientPrefs.data.antialiasing;
		menuItem.scrollFactor.set();
		menuItems.add(menuItem);
		return menuItem;
	}

	var selectedSomethin:Bool = false;

	var timeNotMoving:Float = 0;
	override function update(elapsed:Float)
	{
		if (FlxG.sound.music.volume < 0.8)
			FlxG.sound.music.volume = Math.min(FlxG.sound.music.volume + 0.5 * elapsed, 0.8);

		if (!selectedSomethin)
		{
			if (controls.UI_UP_P)
				changeItem(-1);

			if (controls.UI_DOWN_P)
				changeItem(1);

			var allowMouse:Bool = allowMouse;
			if (allowMouse && ((FlxG.mouse.deltaScreenX != 0 && FlxG.mouse.deltaScreenY != 0) || FlxG.mouse.justPressed)) //FlxG.mouse.deltaScreenX/Y checks is more accurate than FlxG.mouse.justMoved
			{
				allowMouse = false;
				FlxG.mouse.visible = true;
				timeNotMoving = 0;

				var dist:Float = -1;
				var distItem:Int = -1;
				for (i in 0...optionShit.length)
				{
					var memb:FlxSprite = menuItems.members[i];
					if(FlxG.mouse.overlaps(memb))
					{
						var distance:Float = Math.sqrt(Math.pow(memb.getGraphicMidpoint().x - FlxG.mouse.screenX, 2) + Math.pow(memb.getGraphicMidpoint().y - FlxG.mouse.screenY, 2));
						if (dist < 0 || distance < dist)
						{
							dist = distance;
							distItem = i;
							allowMouse = true;
						}
					}
				}

				if(distItem != -1 && curSelected != distItem)
				{
					curSelected = distItem;
					changeItem();
				}
			}
			else
			{
				timeNotMoving += elapsed;
				if(timeNotMoving > 2) FlxG.mouse.visible = false;
			}

			if (controls.BACK)
			{
				selectedSomethin = true;
				FlxG.mouse.visible = false;
				FlxG.sound.play(Paths.sound('cancelMenu'));
				MusicBeatState.switchState(new TitleState());
			}

			if (controls.ACCEPT || (FlxG.mouse.justPressed && allowMouse))
			{
				FlxG.sound.play(Paths.sound('confirmMenu'));
				selectedSomethin = true;
				FlxG.mouse.visible = false;

				if (ClientPrefs.data.flashing)
					FlxFlicker.flicker(flash, 1.1, 0.15, false);

				var item:FlxSprite = menuItems.members[curSelected];
				var option:String = optionShit[curSelected];

				FlxFlicker.flicker(item, 1, 0.06, false, false, function(flick:FlxFlicker)
				{
					switch (option)
					{
						case 'play':
							// Troque por "new StoryMenuState()" se o seu Play for o Story Mode
							MusicBeatState.switchState(new FreeplayState());
						case 'credits':
							MusicBeatState.switchState(new CreditsState());
						case 'options':
							MusicBeatState.switchState(new OptionsState());
							OptionsState.onPlayState = false;
							if (PlayState.SONG != null)
							{
								PlayState.SONG.arrowSkin = null;
								PlayState.SONG.splashSkin = null;
								PlayState.stageUI = 'normal';
							}
						default:
							trace('Menu Item ${option} doesn\'t do anything');
							selectedSomethin = false;
							item.visible = true;
					}
				});

				for (memb in menuItems)
				{
					if(memb == item)
						continue;

					FlxTween.tween(memb, {alpha: 0}, 0.4, {ease: FlxEase.quadOut});
				}
			}
			#if desktop
			if (controls.justPressed('debug_1'))
			{
				selectedSomethin = true;
				FlxG.mouse.visible = false;
				MusicBeatState.switchState(new MasterEditorMenu());
			}
			#end
		}

		super.update(elapsed);
	}

	function changeItem(change:Int = 0)
	{
		curSelected = FlxMath.wrap(curSelected + change, 0, optionShit.length - 1);
		FlxG.sound.play(Paths.sound('scrollMenu'));

		for (item in menuItems)
		{
			item.animation.play('idle');
			item.centerOffsets();
		}

		var selectedItem:FlxSprite = menuItems.members[curSelected];
		selectedItem.animation.play('selected');
		selectedItem.centerOffsets();
	}
}
