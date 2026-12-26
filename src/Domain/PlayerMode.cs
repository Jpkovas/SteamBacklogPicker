namespace Domain;

/// <summary>Who is playing tonight.</summary>
public enum PlayerMode
{
    Any = 0,
    SinglePlayer = 1,
    LocalMultiplayer = 2,
    OnlineMultiplayer = 3,
    Cooperative = 4,
}

public static class PlayerModes
{
    // Steam store category identifiers.
    private const int MultiPlayer = 1;
    private const int SinglePlayer = 2;
    private const int CoOp = 9;
    private const int Mmo = 20;
    private const int SharedScreen = 24;
    private const int CrossPlatformMultiplayer = 27;
    private const int OnlinePvp = 36;
    private const int SharedScreenPvp = 37;
    private const int OnlineCoOp = 38;
    private const int SharedScreenCoOp = 39;
    private const int LanCoOp = 48;

    public static bool Supports(GameEntry game, PlayerMode mode)
    {
        ArgumentNullException.ThrowIfNull(game);
        var categories = game.StoreCategoryIds;
        if (mode == PlayerMode.Any) return true;
        if (categories is null) return false;
        return mode switch
        {
            PlayerMode.SinglePlayer => categories.Contains(SinglePlayer),
            PlayerMode.LocalMultiplayer => categories.Any(id => id is SharedScreen or SharedScreenPvp or SharedScreenCoOp),
            PlayerMode.OnlineMultiplayer => categories.Any(id => id is Mmo or CrossPlatformMultiplayer or OnlinePvp or OnlineCoOp)
                // Older store pages only say "Multi-player". Count those as online unless they are couch games.
                || (categories.Contains(MultiPlayer) && !Supports(game, PlayerMode.LocalMultiplayer)),
            PlayerMode.Cooperative => categories.Any(id => id is CoOp or OnlineCoOp or SharedScreenCoOp or LanCoOp),
            _ => true,
        };
    }
}
