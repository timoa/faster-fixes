"use client";

import { Button } from "@workspace/ui/components/button";
import { GithubIcon } from "@workspace/ui/components/icons/github-icon";

type GitHubNotConnectedProps = {
  githubAppSlug: string;
};

export function GitHubNotConnected({ githubAppSlug }: GitHubNotConnectedProps) {
  return (
    <div className="flex flex-col gap-4">
      <p className="text-sm text-muted-foreground">
        No GitHub account connected.{" "}
        {githubAppSlug
          ? "Install the Faster Fixes GitHub App to enable automatic issue creation from feedback."
          : "This instance has no GitHub App configured."}
      </p>
      {githubAppSlug ? (
        <Button asChild>
          <a
            href={`https://github.com/apps/${githubAppSlug}/installations/new`}
            target="_blank"
            rel="noopener noreferrer"
          >
            <GithubIcon className="size-4" />
            Connect to GitHub
          </a>
        </Button>
      ) : null}
    </div>
  );
}
