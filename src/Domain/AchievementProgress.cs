namespace Domain;

public sealed record class AchievementProgress(int Unlocked, int Total)
{
    public double Ratio => Total <= 0 ? 0d : Math.Clamp((double)Unlocked / Total, 0d, 1d);

    public bool IsComplete => Total > 0 && Unlocked >= Total;
}
