using Domain;
using SteamBacklogPicker.UI.Services.Library;

namespace SteamBacklogPicker.UI.ViewModels;

/// <summary>
/// A game in a list. Texts and artwork are resolved when a control asks for them, so a library with
/// thousands of games only pays for the rows on screen.
/// </summary>
public sealed class LibraryCardViewModel
{
    private readonly ICardContent _content;

    internal LibraryCardViewModel(GameEntry entry, BacklogStatus status, ICardContent content)
    {
        Entry = entry;
        Status = status;
        _content = content;
    }

    public GameEntry Entry { get; }

    public BacklogStatus Status { get; }

    public string Title => Entry.Title;

    public uint? AppId => Entry.SteamAppId;

    public string? CoverImagePath => _content.Cover(Entry);

    /// <summary>Where the game comes from, such as "installed on this computer".</summary>
    public string Reason => _content.Origin(Entry);

    /// <summary>The strongest argument for playing it, or its origin when there is none.</summary>
    public string Highlight => _content.Highlight(Entry, Status);

    /// <summary>Playtime, last session and reviews.</summary>
    public string Activity => _content.Activity(Entry);

    public bool HasActivity => Activity.Length > 0;

    /// <summary>Genres and studio.</summary>
    public string Description => _content.Description(Entry);

    public bool HasDescription => Description.Length > 0;

    public bool HasStatus => Status != BacklogStatus.None;

    /// <summary>Label of the button that changes the backlog status.</summary>
    public string BacklogLabel => _content.StatusLabel(Status);

    /// <summary>Accessible name of the button that changes the backlog status.</summary>
    public string StatusActionName => _content.StatusActionName(Entry);

    public override string ToString() => Title;
}

/// <summary>Resolves what a card shows. Implemented by the workspace, which knows the account and the language.</summary>
internal interface ICardContent
{
    string? Cover(GameEntry game);

    string Origin(GameEntry game);

    string Highlight(GameEntry game, BacklogStatus status);

    string Activity(GameEntry game);

    string Description(GameEntry game);

    string StatusLabel(BacklogStatus status);

    string StatusActionName(GameEntry game);
}
