package states;

import backend.WeekData;
import backend.Highscore;
import backend.HighscoreMisses;
import backend.Song;

import objects.HealthIcon;
import objects.MusicPlayer;

import options.GameplayChangersSubstate;
import substates.ResetScoreSubState;

import flixel.math.FlxMath;
import flixel.util.FlxDestroyUtil;

import openfl.utils.Assets;

import haxe.Json;

// ==========================================================================
//  Nerifai mod - FreeplayState (Psych Engine 1.0.4)
//  Porta do FreeplayState feito para o Codename Engine.
//
//  A lógica da Psych continua igual (score, MusicPlayer com SPACE, CTRL para o
//  Gameplay Changers, RESET para zerar o score, erro de chart...). Só o visual mudou:
//    - fundo branco (sem a cor por música);
//    - uma moldura por WEEK: a da week atual no centro e a vizinha aparecendo ao lado;
//    - a moldura "cresce" na entrada e anima a 4 fps;
//    - dentro da moldura aparece a imagem da week (weekStories);
//    - trocar de week desliza as molduras com cubeOut;
//    - nome da música embaixo, score em cima à direita, acc embaixo à direita.
//
//  Arquivos usados (dentro de images/ do mod):
//    menus/freeplay/moldura.png + moldura.xml        (frames: moldura0000, moldura0001)
//    menus/freeplay/weekStories/<nome da week>.png   (imagem que aparece dentro da moldura)
//
//  Controles:
//    ESQUERDA / DIREITA = troca de WEEK
//    CIMA / BAIXO       = troca de música dentro da week (não faz nada se a week só tem 1 música)
//    ENTER ou clique    = jogar (clicar na moldura vizinha vai pra ela)
//    SPACE / CTRL / RESET / BACK = igual à Psych
// ==========================================================================
class FreeplayState extends MusicBeatState
{
	// ===== CONFIGURAÇÕES FÁCEIS DE MEXER =====
	// Base: tela 1280x720

	// Nome da imagem da week = nome do arquivo da week (data/weeks/<nome>.json).
	// Se não existir, tenta o nome da primeira música da week (ex.: songs/bopeebo -> bopeebo.png).
	var weekStoriesPath:String = 'menus/freeplay/weekStories/'; // pasta das imagens (dentro de images/)
	var molduraPath:String = 'menus/freeplay/moldura';          // atlas da moldura (png + xml)

	var centerX:Float = 640;        // centro X da moldura da week atual
	var centerY:Float = 350;        // centro Y da moldura
	var frameSpacing:Float = 815;   // distância entre uma moldura e a próxima (a vizinha aparece ~45px na lateral)
	var showPrevFrame:Bool = true;  // mostra também a moldura da week anterior aparecendo na esquerda
	var framePadding:Float = 14;    // margem entre a borda da moldura e a imagem de dentro (px)

	var molduraFps:Int = 4;         // velocidade da animação da moldura (2 frames)
	var introDelay:Float = 0.15;    // espera antes da moldura começar a crescer (s)
	var introDuration:Float = 0.9;  // duração do "crescer" na entrada, cubeOut (s)
	var slideDuration:Float = 0.6;  // duração da troca de uma moldura pra outra, cubeOut (s)

	var textColor:FlxColor = FlxColor.BLACK;
	var songNameY:Float = 640;      // y do nome da música
	var songNameSize:Int = 48;
	var scoreSize:Int = 40;
	var statsSize:Int = 40;
	var statsY:Float = 612;         // y do bloco acc/misses (maior = mais pra baixo)

	// Misses: precisa do backend/HighscoreMisses.hx e de uma linha no PlayState (veja o leia-me).
	// Sem isso aparece sempre "--". Ponha false para esconder a linha.
	var showMisses:Bool = true;

	// Texto de comandos no canto superior esquerdo (só mostra o que serve para a week atual)
	var showHints:Bool = true;
	var hintSize:Int = 22;

	// Saída (voltar ao menu): a moldura encolhe (reverso da entrada) e aí o menu monta de volta
	var outroDuration:Float = 0.6;

	// A barrinha de dicas de baixo ("Press SPACE to listen...") da Psych. O layout novo não tem.
	var showTip:Bool = false;
	// =========================================

	var songs:Array<SongMetadata> = [];

	var selector:FlxText;
	private static var curSelected:Int = 0;
	var lerpSelected:Float = 0;
	var curDifficulty:Int = -1;
	private static var lastDifficultyName:String = Difficulty.getDefault();

	// scoreBG / diffText não aparecem no layout novo, mas o MusicPlayer da Psych mexe neles,
	// então continuam existindo (invisíveis)
	var scoreBG:FlxSprite;
	var scoreText:FlxText;
	var diffText:FlxText;
	var lerpScore:Int = 0;
	var lerpRating:Float = 0;
	var intendedScore:Int = 0;
	var intendedRating:Float = 0;
	var intendedMisses:Int = -1;

	// Lista original da Psych: continua criada por compatibilidade, mas nunca é desenhada
	private var grpSongs:FlxTypedGroup<Alphabet>;
	private var curPlaying:Bool = false;

	private var iconArray:Array<HealthIcon> = [];

	var bg:FlxSprite;
	var intendedColor:Int;

	var missingTextBG:FlxSprite;
	var missingText:FlxText;

	var bottomString:String;
	var bottomText:FlxText;
	var bottomBG:FlxSprite;

	var player:MusicPlayer;

	// ----- visual novo -----
	var wkFirst:Array<Int> = [];      // wkFirst[g] = índice da primeira música da week g
	var wkLast:Array<Int> = [];       // wkLast[g]  = índice da última música da week g
	var songWeek:Array<Int> = [];     // songWeek[i] = week (grupo) da música i
	var wkMold:Array<FlxSprite> = []; // moldura de cada week
	var wkImg:Array<FlxSprite> = [];  // imagem de cada week (null se não existir)
	var wkFit:Array<Float> = [];      // escala que faz a imagem caber na moldura

	var camPos:{v:Float} = {v: 0.0};    // posição (em weeks) do carrossel; o tween anima este valor
	var introAnim:{v:Float} = {v: 0.0}; // 0 -> 1 na entrada (escala da moldura e alpha dos textos)
	var weekTarget:Int = -1;

	var songNameT:FlxText;
	var statsT:FlxText;
	var hintT:FlxText;
	var leaving:Bool = false;
	var ratingStr:String = '0.00';
	var mouseIdle:Float = 0;

	override function create()
	{
		//Paths.clearStoredMemory();
		//Paths.clearUnusedMemory();
		
		persistentUpdate = true;
		PlayState.isStoryMode = false;
		WeekData.reloadWeekFiles(false);

		#if DISCORD_ALLOWED
		// Updating Discord Rich Presence
		DiscordClient.changePresence("In the Menus", null);
		#end

		if(WeekData.weeksList.length < 1)
		{
			FlxTransitionableState.skipNextTransIn = true;
			persistentUpdate = false;
			MusicBeatState.switchState(new states.ErrorState("NO WEEKS ADDED FOR FREEPLAY\n\nPress ACCEPT to go to the Week Editor Menu.\nPress BACK to return to Main Menu.",
				function() MusicBeatState.switchState(new states.editors.WeekEditorState()),
				function() MusicBeatState.switchState(new states.MainMenuState())));
			return;
		}

		for (i in 0...WeekData.weeksList.length)
		{
			if(weekIsLocked(WeekData.weeksList[i])) continue;

			var leWeek:WeekData = WeekData.weeksLoaded.get(WeekData.weeksList[i]);
			var leSongs:Array<String> = [];
			var leChars:Array<String> = [];

			for (j in 0...leWeek.songs.length)
			{
				leSongs.push(leWeek.songs[j][0]);
				leChars.push(leWeek.songs[j][1]);
			}

			WeekData.setDirectoryFromWeek(leWeek);
			for (song in leWeek.songs)
			{
				var colors:Array<Int> = song[2];
				if(colors == null || colors.length < 3)
				{
					colors = [146, 113, 253];
				}
				addSong(song[0], i, song[1], FlxColor.fromRGB(colors[0], colors[1], colors[2]));
			}
		}
		Mods.loadTopMod();

		// Fundo branco do conceito (a Psych usava o menuDesat colorido)
		bg = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.WHITE);
		bg.scrollFactor.set();
		add(bg);

		grpSongs = new FlxTypedGroup<Alphabet>();
		add(grpSongs);

		for (i in 0...songs.length)
		{
			var songText:Alphabet = new Alphabet(90, 320, songs[i].songName, true);
			songText.targetY = i;
			grpSongs.add(songText);

			songText.scaleX = Math.min(1, 980 / songText.width);
			songText.snapToPosition();

			Mods.currentModDirectory = songs[i].folder;
			var icon:HealthIcon = new HealthIcon(songs[i].songCharacter);
			icon.sprTracker = songText;

			
			// a lista original nunca é desenhada (o layout novo usa as molduras)
			songText.visible = songText.active = songText.isMenuItem = false;
			icon.visible = icon.active = false;

			// using a FlxGroup is too much fuss!
			iconArray.push(icon);
			add(icon);
		}

		// Agrupa as músicas em weeks e cria uma moldura (com a imagem da week dentro) por week
		var lastWeekNum:Int = -999;
		for (i in 0...songs.length)
		{
			if (wkFirst.length == 0 || songs[i].week != lastWeekNum)
			{
				lastWeekNum = songs[i].week;
				wkFirst.push(i);
				wkLast.push(i);
			}
			else wkLast[wkLast.length - 1] = i;
			songWeek.push(wkFirst.length - 1);
		}

		for (g in 0...wkFirst.length)
		{
			var first:Int = wkFirst[g];

			// procura os arquivos na pasta do mod dessa week
			Mods.currentModDirectory = songs[first].folder;

			var mold:FlxSprite = new FlxSprite(0, 0);
			var moldGraphic = Paths.image(molduraPath);
			if (moldGraphic != null)
			{
				mold.frames = Paths.getSparrowAtlas(molduraPath);
				mold.animation.addByPrefix('idle', 'moldura', molduraFps, true);
				mold.animation.play('idle');
			}
			else mold.makeGraphic(436, 440, FlxColor.BLACK); // moldura.png não encontrada: caixa preta no lugar
			mold.updateHitbox();
			mold.scrollFactor.set();
			mold.antialiasing = ClientPrefs.data.antialiasing;

			var weekFile:String = WeekData.weeksList[songs[first].week];
			var imgGraphic = Paths.image(weekStoriesPath + weekFile);
			if (imgGraphic == null)
				imgGraphic = Paths.image(weekStoriesPath + Paths.formatToSongPath(songs[first].songName));

			var img:FlxSprite = null;
			var fit:Float = 1;
			if (imgGraphic != null)
			{
				img = new FlxSprite(0, 0).loadGraphic(imgGraphic);
				img.scrollFactor.set();
				img.antialiasing = ClientPrefs.data.antialiasing;
				// cabe inteira dentro da moldura (sem cortar)
				fit = Math.min((mold.width - framePadding * 2) / img.width, (mold.height - framePadding * 2) / img.height);
			}

			// imagem POR CIMA da moldura (o miolo da moldura é branco opaco), dentro da margem
			add(mold);
			if (img != null) add(img);
			wkMold.push(mold);
			wkImg.push(img);
			wkFit.push(fit);
		}
		WeekData.setDirectoryFromWeek();

		// Placar: o scoreText vira o "score: N" do canto superior direito.
		// scoreBG e diffText ficam invisíveis (o MusicPlayer da Psych mexe neles, então precisam existir)
		scoreText = new FlxText(FlxG.width - 420, 14, 400, "", scoreSize);
		scoreText.setFormat(Paths.font("vcr.ttf"), scoreSize, textColor, RIGHT);
		scoreText.scrollFactor.set();
		scoreText.alpha = 0;

		scoreBG = new FlxSprite(scoreText.x - 6, 0).makeGraphic(1, 66, 0xFF000000);
		scoreBG.alpha = 0;

		diffText = new FlxText(scoreText.x, scoreText.y + 44, 0, "", 24);
		diffText.font = scoreText.font;
		diffText.alpha = 0;

		add(scoreText);

		// Nome da música (embaixo, centralizado) e acc (embaixo à direita)
		songNameT = new FlxText(0, songNameY, FlxG.width, "", songNameSize);
		songNameT.setFormat(Paths.font("vcr.ttf"), songNameSize, textColor, CENTER);
		songNameT.scrollFactor.set();
		songNameT.alpha = 0;
		add(songNameT);

		statsT = new FlxText(FlxG.width - 420, statsY, 400, "", statsSize);
		statsT.setFormat(Paths.font("vcr.ttf"), statsSize, textColor, RIGHT);
		statsT.scrollFactor.set();
		statsT.alpha = 0;
		add(statsT);

		hintT = new FlxText(20, 14, 600, "", hintSize);
		hintT.setFormat(Paths.font("vcr.ttf"), hintSize, textColor, LEFT);
		hintT.scrollFactor.set();
		hintT.alpha = 0;
		hintT.visible = showHints;
		add(hintT);

		missingTextBG = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		missingTextBG.alpha = 0.6;
		missingTextBG.visible = false;
		add(missingTextBG);
		
		missingText = new FlxText(50, 0, FlxG.width - 100, '', 24);
		missingText.setFormat(Paths.font("vcr.ttf"), 24, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		missingText.scrollFactor.set();
		missingText.visible = false;
		add(missingText);

		if(curSelected >= songs.length) curSelected = 0;
		intendedColor = songs[curSelected].color;
		lerpSelected = curSelected;

		curDifficulty = Math.round(Math.max(0, Difficulty.defaultList.indexOf(lastDifficultyName)));

		// Barra de dicas: o MusicPlayer troca o texto dela, então ela existe sempre; só fica visível se showTip = true
		bottomBG = new FlxSprite(0, FlxG.height - 26).makeGraphic(FlxG.width, 26, 0xFF000000);
		bottomBG.alpha = 0.6;
		bottomBG.visible = showTip;
		add(bottomBG);

		var leText:String = Language.getPhrase("freeplay_tip", "Press SPACE to listen to the Song / Press CTRL to open the Gameplay Changers Menu / Press RESET to Reset your Score and Accuracy.");
		bottomString = leText;
		var size:Int = 16;
		bottomText = new FlxText(bottomBG.x, bottomBG.y + 4, FlxG.width, leText, size);
		bottomText.setFormat(Paths.font("vcr.ttf"), size, FlxColor.WHITE, CENTER);
		bottomText.scrollFactor.set();
		bottomText.visible = showTip;
		add(bottomText);
		
		player = new MusicPlayer(this);
		add(player);

		// Começa já na week da música selecionada e faz a moldura crescer
		camPos.v = songWeek[curSelected];
		weekTarget = songWeek[curSelected];
		FlxTween.tween(introAnim, {v: 1}, introDuration, {ease: FlxEase.cubeOut, startDelay: introDelay});
		
		changeSelection();
		updateTexts();
		super.create();
	}

	override function closeSubState()
	{
		changeSelection(0, false);
		persistentUpdate = true;
		super.closeSubState();
	}

	public function addSong(songName:String, weekNum:Int, songCharacter:String, color:Int)
	{
		songs.push(new SongMetadata(songName, weekNum, songCharacter, color));
	}

	function weekIsLocked(name:String):Bool
	{
		var leWeek:WeekData = WeekData.weeksLoaded.get(name);
		return (!leWeek.startUnlocked && leWeek.weekBefore.length > 0 && (!StoryMenuState.weekCompleted.exists(leWeek.weekBefore) || !StoryMenuState.weekCompleted.get(leWeek.weekBefore)));
	}

	var holdTime:Float = 0; // o MusicPlayer da Psych usa esta variável
	var instPlaying:Int = -1;
	public static var vocals:FlxSound = null;
	public static var opponentVocals:FlxSound = null;

	var stopMusicPlay:Bool = false;
	override function update(elapsed:Float)
	{
		if(WeekData.weeksList.length < 1)
			return;

		// saindo: só anima (sem aceitar input)
		if (leaving)
		{
			updateTexts(elapsed);
			super.update(elapsed);
			return;
		}

		if (FlxG.sound.music.volume < 0.7)
			FlxG.sound.music.volume += 0.5 * elapsed;

		lerpScore = Math.floor(FlxMath.lerp(intendedScore, lerpScore, Math.exp(-elapsed * 24)));
		lerpRating = FlxMath.lerp(intendedRating, lerpRating, Math.exp(-elapsed * 12));

		if (Math.abs(lerpScore - intendedScore) <= 10)
			lerpScore = intendedScore;
		if (Math.abs(lerpRating - intendedRating) <= 0.01)
			lerpRating = intendedRating;

		var ratingSplit:Array<String> = Std.string(CoolUtil.floorDecimal(lerpRating * 100, 2)).split('.');
		if(ratingSplit.length < 2) //No decimals, add an empty space
			ratingSplit.push('');
		
		while(ratingSplit[1].length < 2) //Less than 2 decimals in it, add decimals then
			ratingSplit[1] += '0';
		ratingStr = ratingSplit.join('.');

		// Mouse: aparece quando mexe e some depois de 2s parado (igual ao menu principal)
		if (FlxG.mouse.deltaScreenX != 0 || FlxG.mouse.deltaScreenY != 0 || FlxG.mouse.justPressed)
		{
			FlxG.mouse.visible = true;
			mouseIdle = 0;
		}
		else
		{
			mouseIdle += elapsed;
			if (mouseIdle > 2) FlxG.mouse.visible = false;
		}

		var mouseAccept:Bool = false;
		if (!player.playingMusic)
		{
			scoreText.text = Language.getPhrase('freeplay_score', 'score: {1}', [lerpScore]);
			positionHighscore();
			
			if(songs.length > 1)
			{
				// ESQUERDA / DIREITA = week | CIMA / BAIXO = música dentro da week
				if (controls.UI_LEFT_P) changeWeek(-1);
				else if (controls.UI_RIGHT_P) changeWeek(1);

				if (controls.UI_UP_P) changeSongInWeek(-1);
				else if (controls.UI_DOWN_P) changeSongInWeek(1);
			}

			// Mouse: clicar na moldura da week atual confirma; clicar na vizinha vai pra ela
			if (FlxG.mouse.justPressed && introAnim.v > 0.95)
			{
				var cur:Int = songWeek[curSelected];
				if (FlxG.mouse.overlaps(wkMold[cur]))
					mouseAccept = true;
				else if (cur + 1 < wkMold.length && FlxG.mouse.overlaps(wkMold[cur + 1]))
					selectWeek(cur + 1);
				else if (showPrevFrame && cur - 1 >= 0 && FlxG.mouse.overlaps(wkMold[cur - 1]))
					selectWeek(cur - 1);
			}
		}

		if (controls.BACK)
		{
			if (player.playingMusic)
			{
				FlxG.sound.music.stop();
				destroyFreeplayVocals();
				FlxG.sound.music.volume = 0;
				instPlaying = -1;

				player.playingMusic = false;
				player.switchPlayMusic();

				FlxG.sound.playMusic(Paths.music('freakyMenu'), 0);
				FlxTween.tween(FlxG.sound.music, {volume: 1}, 1);
			}
			else 
			{
				// reverso do menu -> freeplay: a moldura encolhe e o menu monta de volta (sem o degradê preto)
				leaving = true;
				persistentUpdate = false;
				FlxG.mouse.visible = false;
				FlxG.sound.play(Paths.sound('cancelMenu'));
				FlxTween.cancelTweensOf(introAnim);
				FlxTween.tween(introAnim, {v: 0}, outroDuration, {
					ease: FlxEase.cubeIn,
					onComplete: function(twn:FlxTween)
					{
						FlxTransitionableState.skipNextTransIn = true;
						FlxTransitionableState.skipNextTransOut = true;
						MainMenuState.fromFreeplay = true;
						MusicBeatState.switchState(new MainMenuState());
					}
				});
			}
		}

		if(FlxG.keys.justPressed.CONTROL && !player.playingMusic)
		{
			persistentUpdate = false;
			openSubState(new GameplayChangersSubstate());
		}
		else if(FlxG.keys.justPressed.SPACE)
		{
			if(instPlaying != curSelected && !player.playingMusic)
			{
				destroyFreeplayVocals();
				FlxG.sound.music.volume = 0;

				Mods.currentModDirectory = songs[curSelected].folder;
				var poop:String = Highscore.formatSong(songs[curSelected].songName.toLowerCase(), curDifficulty);
				Song.loadFromJson(poop, songs[curSelected].songName.toLowerCase());
				if (PlayState.SONG.needsVoices)
				{
					vocals = new FlxSound();
					try
					{
						var playerVocals:String = getVocalFromCharacter(PlayState.SONG.player1);
						var loadedVocals = Paths.voices(PlayState.SONG.song, (playerVocals != null && playerVocals.length > 0) ? playerVocals : 'Player');
						if(loadedVocals == null) loadedVocals = Paths.voices(PlayState.SONG.song);
						
						if(loadedVocals != null && loadedVocals.length > 0)
						{
							vocals.loadEmbedded(loadedVocals);
							FlxG.sound.list.add(vocals);
							vocals.persist = vocals.looped = true;
							vocals.volume = 0.8;
							vocals.play();
							vocals.pause();
						}
						else vocals = FlxDestroyUtil.destroy(vocals);
					}
					catch(e:Dynamic)
					{
						vocals = FlxDestroyUtil.destroy(vocals);
					}
					
					opponentVocals = new FlxSound();
					try
					{
						//trace('please work...');
						var oppVocals:String = getVocalFromCharacter(PlayState.SONG.player2);
						var loadedVocals = Paths.voices(PlayState.SONG.song, (oppVocals != null && oppVocals.length > 0) ? oppVocals : 'Opponent');
						
						if(loadedVocals != null && loadedVocals.length > 0)
						{
							opponentVocals.loadEmbedded(loadedVocals);
							FlxG.sound.list.add(opponentVocals);
							opponentVocals.persist = opponentVocals.looped = true;
							opponentVocals.volume = 0.8;
							opponentVocals.play();
							opponentVocals.pause();
							//trace('yaaay!!');
						}
						else opponentVocals = FlxDestroyUtil.destroy(opponentVocals);
					}
					catch(e:Dynamic)
					{
						//trace('FUUUCK');
						opponentVocals = FlxDestroyUtil.destroy(opponentVocals);
					}
				}

				FlxG.sound.playMusic(Paths.inst(PlayState.SONG.song), 0.8);
				FlxG.sound.music.pause();
				instPlaying = curSelected;

				player.playingMusic = true;
				player.curTime = 0;
				player.switchPlayMusic();
				player.pauseOrResume(true);
			}
			else if (instPlaying == curSelected && player.playingMusic)
			{
				player.pauseOrResume(!player.playing);
			}
		}
		else if ((controls.ACCEPT || mouseAccept) && !player.playingMusic)
		{
			if (!startSong())
			{
				updateTexts(elapsed);
				super.update(elapsed);
				return;
			}
		}
		else if(controls.RESET && !player.playingMusic)
		{
			persistentUpdate = false;
			openSubState(new ResetScoreSubState(songs[curSelected].songName, curDifficulty, songs[curSelected].songCharacter));
			FlxG.sound.play(Paths.sound('scrollMenu'));
		}

		updateTexts(elapsed);
		super.update(elapsed);
	}

	// Abre a música selecionada no PlayState. Devolve false se o chart deu erro (a mensagem aparece na tela)
	function startSong():Bool
	{
		persistentUpdate = false;
		var songLowercase:String = Paths.formatToSongPath(songs[curSelected].songName);
		var poop:String = Highscore.formatSong(songLowercase, curDifficulty);

		try
		{
			Song.loadFromJson(poop, songLowercase);
			PlayState.isStoryMode = false;
			PlayState.storyDifficulty = curDifficulty;

			trace('CURRENT WEEK: ' + WeekData.getWeekFileName());
		}
		catch(e:haxe.Exception)
		{
			trace('ERROR! ${e.message}');

			var errorStr:String = e.message;
			if(errorStr.contains('There is no TEXT asset with an ID of')) errorStr = 'Missing file: ' + errorStr.substring(errorStr.indexOf(songLowercase), errorStr.length-1); //Missing chart
			else errorStr += '\n\n' + e.stack;

			missingText.text = 'ERROR WHILE LOADING CHART:\n$errorStr';
			missingText.screenCenter(Y);
			missingText.visible = true;
			missingTextBG.visible = true;
			FlxG.sound.play(Paths.sound('cancelMenu'));
			return false;
		}

		@:privateAccess
		if(PlayState._lastLoadedModDirectory != Mods.currentModDirectory)
		{
			trace('CHANGED MOD DIRECTORY, RELOADING STUFF');
			Paths.freeGraphicsFromMemory();
		}
		FlxG.mouse.visible = false;
		LoadingState.prepareToSong();
		LoadingState.loadAndSwitchState(new PlayState());
		#if !SHOW_LOADING_SCREEN FlxG.sound.music.stop(); #end
		stopMusicPlay = true;

		destroyFreeplayVocals();
		#if (MODS_ALLOWED && DISCORD_ALLOWED)
		DiscordClient.loadModRPC();
		#end
		return true;
	}
	
	function getVocalFromCharacter(char:String)
	{
		try
		{
			var path:String = Paths.getPath('characters/$char.json', TEXT);
			#if MODS_ALLOWED
			var character:Dynamic = Json.parse(File.getContent(path));
			#else
			var character:Dynamic = Json.parse(Assets.getText(path));
			#end
			return character.vocals_file;
		}
		catch (e:Dynamic) {}
		return null;
	}

	public static function destroyFreeplayVocals() {
		if(vocals != null) vocals.stop();
		vocals = FlxDestroyUtil.destroy(vocals);

		if(opponentVocals != null) opponentVocals.stop();
		opponentVocals = FlxDestroyUtil.destroy(opponentVocals);
	}

	function changeDiff(change:Int = 0)
	{
		if (player.playingMusic)
			return;

		curDifficulty = FlxMath.wrap(curDifficulty + change, 0, Difficulty.list.length-1);
		#if !switch
		intendedScore = Highscore.getScore(songs[curSelected].songName, curDifficulty);
		intendedRating = Highscore.getRating(songs[curSelected].songName, curDifficulty);
		intendedMisses = HighscoreMisses.get(songs[curSelected].songName, curDifficulty);
		#end

		lastDifficultyName = Difficulty.getString(curDifficulty, false);
		var displayDiff:String = Difficulty.getString(curDifficulty);
		if (Difficulty.list.length > 1)
			diffText.text = '< ' + displayDiff.toUpperCase() + ' >';
		else
			diffText.text = displayDiff.toUpperCase();

		positionHighscore();
		missingText.visible = false;
		missingTextBG.visible = false;
	}

	function changeSelection(change:Int = 0, playSound:Bool = true)
	{
		if (player.playingMusic)
			return;

		curSelected = FlxMath.wrap(curSelected + change, 0, songs.length-1);
		_updateSongLastDifficulty();
		if(playSound) FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);

		Mods.currentModDirectory = songs[curSelected].folder;
		PlayState.storyWeek = songs[curSelected].week;
		Difficulty.loadFromWeek();
		
		var savedDiff:String = songs[curSelected].lastDifficulty;
		var lastDiff:Int = Difficulty.list.indexOf(lastDifficultyName);
		if(savedDiff != null && !Difficulty.list.contains(savedDiff) && Difficulty.list.contains(savedDiff))
			curDifficulty = Math.round(Math.max(0, Difficulty.list.indexOf(savedDiff)));
		else if(lastDiff > -1)
			curDifficulty = lastDiff;
		else if(Difficulty.list.contains(Difficulty.getDefault()))
			curDifficulty = Math.round(Math.max(0, Difficulty.defaultList.indexOf(Difficulty.getDefault())));
		else
			curDifficulty = 0;

		changeDiff();
		_updateSongLastDifficulty();

		// carrossel: desliza até a moldura da week da música e atualiza o nome
		var target:Int = songWeek[curSelected];
		if (target != weekTarget)
		{
			weekTarget = target;
			FlxTween.cancelTweensOf(camPos);
			FlxTween.tween(camPos, {v: target}, slideDuration, {ease: FlxEase.cubeOut});
		}
		if (songNameT != null) songNameT.text = songs[curSelected].songName;
		refreshHints();
	}

	// Texto de comandos: só lista o que funciona na week atual
	function refreshHints()
	{
		if (hintT == null) return;
		var g:Int = songWeek[curSelected];
		var lines:Array<String> = [];
		if (wkFirst.length > 1) lines.push('ESQ / DIR : trocar week');
		if (wkFirst[g] != wkLast[g]) lines.push('CIMA / BAIXO : trocar musica');
		lines.push('ENTER : jogar');
		lines.push('ESC : voltar');
		hintT.text = lines.join('\n');
	}

	// Vai para a week indicada (o grupo, não o índice da música): seleciona a primeira música dela
	function selectWeek(g:Int)
	{
		if (g == songWeek[curSelected]) return;
		curSelected = wkFirst[g];
		changeSelection();
	}

	function changeWeek(dir:Int)
	{
		if (wkFirst.length < 2) return;
		selectWeek(FlxMath.wrap(songWeek[curSelected] + dir, 0, wkFirst.length - 1));
	}

	// Troca de música sem sair da week atual (só faz algo se a week tiver mais de uma música)
	function changeSongInWeek(dir:Int)
	{
		var g:Int = songWeek[curSelected];
		if (wkFirst[g] == wkLast[g]) return;
		curSelected = FlxMath.wrap(curSelected + dir, wkFirst[g], wkLast[g]);
		changeSelection();
	}

	inline private function _updateSongLastDifficulty()
		songs[curSelected].lastDifficulty = Difficulty.getString(curDifficulty, false);

	// Mantém o placar no canto (o MusicPlayer chama isto quando volta do modo player)
	private function positionHighscore()
	{
		scoreText.setPosition(FlxG.width - 420, 14);
		scoreBG.setPosition(scoreText.x - 6, 0);
		diffText.setPosition(scoreText.x, scoreText.y + 44);
	}

	// Coloca as molduras: a da week atual no centro, as outras espaçadas por frameSpacing.
	// (mantém o nome da função da Psych: aqui ela atualiza o carrossel e os textos novos)
	public function updateTexts(elapsed:Float = 0.0)
	{
		var s:Float = introAnim.v;
		for (i in 0...wkMold.length)
		{
			var mold:FlxSprite = wkMold[i];
			var img:FlxSprite = wkImg[i];
			var off:Float = (i - camPos.v) * frameSpacing;

			var vis:Bool = s > 0.001 && Math.abs(off) < (FlxG.width / 2 + mold.width);
			if (!showPrevFrame && off < -frameSpacing * 0.5) vis = false;
			mold.visible = vis;
			if (img != null) img.visible = vis;
			if (!vis) continue;

			var cx:Float = centerX + off;
			// a escala é feita a partir do centro, então posiciona pelo tamanho sem escala
			mold.scale.set(s, s);
			mold.setPosition(cx - mold.width / 2, centerY - mold.height / 2);
			if (img != null)
			{
				img.scale.set(wkFit[i] * s, wkFit[i] * s);
				img.setPosition(cx - img.width / 2, centerY - img.height / 2);
			}
		}

		// textos aparecem junto com a moldura
		songNameT.alpha = s;
		scoreText.alpha = s;
		statsT.alpha = s;
		hintT.alpha = s;
		hintT.visible = showHints && !player.playingMusic;
		statsT.visible = !player.playingMusic; // o MusicPlayer usa o canto da tela enquanto toca

		var acc:String = (intendedScore > 0 || intendedRating > 0) ? ratingStr + '%' : '--';
		var st:String = 'acc: ' + acc;
		if (showMisses) st += '\nmisses: ' + ((intendedScore > 0 && intendedMisses >= 0) ? Std.string(intendedMisses) : '--');
		if (statsT.text != st) statsT.text = st;
	}

	override function destroy():Void
	{
		super.destroy();

		FlxG.mouse.visible = false;
		FlxG.autoPause = ClientPrefs.data.autoPause;
		if (!FlxG.sound.music.playing && !stopMusicPlay)
			FlxG.sound.playMusic(Paths.music('freakyMenu'));
	}	
}

class SongMetadata
{
	public var songName:String = "";
	public var week:Int = 0;
	public var songCharacter:String = "";
	public var color:Int = -7179779;
	public var folder:String = "";
	public var lastDifficulty:String = null;

	public function new(song:String, week:Int, songCharacter:String, color:Int)
	{
		this.songName = song;
		this.week = week;
		this.songCharacter = songCharacter;
		this.color = color;
		this.folder = Mods.currentModDirectory;
		if(this.folder == null) this.folder = '';
	}
}
