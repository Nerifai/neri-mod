package states;

import flixel.effects.FlxFlicker;
import flixel.util.FlxSpriteUtil;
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
	var logo:FlxSprite;
	var char:FlxSprite;
	var rope:FlxSprite;
	var shadow:FlxSprite;

	// usados pela animação de saída (posições de antes de sair)
	var plateBaseY:Array<Float> = [];
	var ropeY:Float = 0;
	var logoY:Float = 0;
	var charY:Float = 0;
	var shadowY:Float = 0;
	var exitAnim:{t:Float} = {t: 0.0}; // 0 -> 1 durante a saída (o tween anima este valor)

	// O Freeplay liga isto ao voltar: o menu monta de volta (reverso da saída), sem degradê
	public static var fromFreeplay:Bool = false;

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

	// Animação de saída ao confirmar uma placa (cubeInOut):
	// placas, corda e logo sobem; boneco e sombra descem
	var exitDuration:Float = 1.8;   // duração da saída em segundos (maior = mais lento). A troca de tela espera ela terminar
	var upDistance:Float = 720;     // quanto placas/corda/logo sobem (px)
	var downDistance:Float = 720;   // quanto boneco/sombra descem (px)
	// =========================================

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

		// Sombra do boneco
		shadow = new FlxSprite(765, 600).makeGraphic(355, 85, FlxColor.TRANSPARENT, true);
		FlxSpriteUtil.drawEllipse(shadow, 0, 0, 355, 85, 0xFF6E6E6E);
		shadow.antialiasing = ClientPrefs.data.antialiasing;
		shadow.scrollFactor.set();
		add(shadow);

		// Corda: fica ATRÁS das placas (é adicionada antes do menuItems)
		// O y controla até onde a ponta desfiada aparece embaixo da placa Credits (maior = mais pra baixo)
		rope = new FlxSprite(108, -40).loadGraphic(Paths.image('placas/corda'));
		rope.antialiasing = ClientPrefs.data.antialiasing;
		rope.scrollFactor.set();
		add(rope);

		// Placas
		menuItems = new FlxTypedGroup<FlxSprite>();
		add(menuItems);

		for (num => option in optionShit)
			createMenuItem(option, plateCenters[num][0], plateCenters[num][1]);

		// Logo
		logo = new FlxSprite(162, 38);
		logo.frames = Paths.getSparrowAtlas('placas/menuLogo');
		logo.animation.addByPrefix('idle', 'logo', logoFps, true);
		logo.animation.play('idle');
		logo.antialiasing = ClientPrefs.data.antialiasing;
		logo.scrollFactor.set();
		add(logo);

		// Boneco dançando
		char = new FlxSprite(855, 172);
		char.frames = Paths.getSparrowAtlas('characters/nerifai_dancing');
		char.animation.addByPrefix('dance', 'dance', charFps, true);
		char.animation.play('dance');
		char.scale.set(charScale, charScale);
		char.updateHitbox();
		char.antialiasing = ClientPrefs.data.antialiasing;
		char.scrollFactor.set();
		add(char);

		changeItem();

		// Voltando do Freeplay: começa tudo fora da tela e volta pro lugar (reverso da saída):
		// placas, corda e logo descem; boneco e sombra sobem. Sem degradê.
		if (fromFreeplay)
		{
			fromFreeplay = false;
			captureBase();
			exitAnim.t = 1;
			applyExit();
			selectedSomethin = true; // sem input até terminar
			FlxTween.tween(exitAnim, {t: 0}, exitDuration, {
				ease: FlxEase.cubeInOut,
				onUpdate: function(twn:FlxTween) applyExit(),
				onComplete: function(twn:FlxTween) { selectedSomethin = false; }
			});
		}

		#if ACHIEVEMENTS_ALLOWED
		// Unlocks "Freaky on a Friday Night" achievement if it's a Friday and between 18:00 PM and 23:59 PM
		var leDate = Date.now();
		if (leDate.getDay() == 5 && leDate.getHours() >= 18)
			Achievements.unlock('friday_night_play');

		#if MODS_ALLOWED
		Achievements.reloadList();
		#end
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
				var option:String = optionShit[curSelected];
				if (option != 'play' && option != 'options' && option != 'credits')
				{
					trace('Menu Item ${option} doesn\'t do anything');
				}
				else
				{
					FlxG.sound.play(Paths.sound('confirmMenu'));
					selectedSomethin = true;
					FlxG.mouse.visible = false;

					// a placa escolhida pisca 1s e termina visível (as outras não somem)
					FlxFlicker.flicker(menuItems.members[curSelected], 1, 0.06, true, false);

					// guarda as posições de antes de sair
					captureBase();

					// a troca de tela só acontece quando a animação de saída termina
					FlxTween.tween(exitAnim, {t: 1}, exitDuration, {
						ease: FlxEase.cubeInOut,
						onUpdate: function(twn:FlxTween) applyExit(),
						onComplete: function(twn:FlxTween) goTo(option)
					});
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

	// Guarda as posições "normais" (de antes de sair)
	function captureBase()
	{
		plateBaseY = [for (memb in menuItems.members) memb.y];
		ropeY = rope.y;
		logoY = logo.y;
		charY = char.y;
		shadowY = shadow.y;
	}

	// Aplica o deslocamento da saída (t vai de 0 a 1 com cubeInOut)
	function applyExit()
	{
		var up:Float = exitAnim.t * upDistance;
		var down:Float = exitAnim.t * downDistance;
		for (i in 0...menuItems.members.length)
			menuItems.members[i].y = plateBaseY[i] - up;
		rope.y = ropeY - up;
		logo.y = logoY - up;
		char.y = charY + down;
		shadow.y = shadowY + down;
	}

	// Troca de tela de verdade (chamada quando a animação de saída termina)
	function goTo(option:String)
	{
		switch (option)
		{
			case 'play':
				// Sem o degradê de transição (saída daqui e entrada do Freeplay): o Freeplay faz a própria entrada
				FlxTransitionableState.skipNextTransIn = true;
				FlxTransitionableState.skipNextTransOut = true;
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
		}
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
