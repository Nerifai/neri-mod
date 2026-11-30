package backend;

// Guarda os misses do MELHOR score de cada música/dificuldade (a Psych só guarda score e accuracy).
// Usa o mesmo save da Psych (FlxG.save.data.songMisses), então não mexe no Highscore.hx.
class HighscoreMisses
{
	public static var songMisses:Map<String, Int> = new Map<String, Int>();
	static var loaded:Bool = false;

	static function ensureLoaded():Void
	{
		if (loaded) return;
		loaded = true;
		if (FlxG.save.data.songMisses != null)
			songMisses = FlxG.save.data.songMisses;
	}

	// Chame no PlayState ANTES do Highscore.saveScore: só grava quando o score é um novo recorde,
	// igual ao que o saveScore faz com o score.
	public static function save(song:String, score:Int, diff:Int, misses:Int):Void
	{
		ensureLoaded();
		if (score <= Highscore.getScore(song, diff)) return;

		songMisses.set(Highscore.formatSong(song, diff), misses);
		FlxG.save.data.songMisses = songMisses;
		FlxG.save.flush();
	}

	// -1 = sem registro (música nunca jogada, score resetado ou recorde de antes desta função)
	public static function get(song:String, diff:Int):Int
	{
		ensureLoaded();
		var key:String = Highscore.formatSong(song, diff);
		return songMisses.exists(key) ? songMisses.get(key) : -1;
	}
}
