{inputs, ...}: {
  flake-file.inputs.nixcord = {
    url = "github:4evy/nixcord";
    group = "desktop";
  };
  flake.homeModules.discord = {lib, ...}: let
    # Equicord-2 is crashing on current Phoenix Canary and has most plugins
    # unported; flip this to switch the client mod back to Equicord
    useEquicord = false;
  in {
    imports = [
      inputs.nixcord.homeModules.nixcord
    ];

    programs.nixcord = {
      enable = true;
      discord.electron.enable = false;
      discord.phoenix = {
        enable = true;
        clientMod =
          if useEquicord
          then "equicord"
          else "sunbird";
      };

      config.plugins.sunbird = lib.mkIf (!useEquicord) {
        anonymise-file-names.enable = true;
        call-timer.enable = true;
        clear-urls.enable = true;
        fix-embeds.enable = true;
        new-guild-settings.enable = true;
        no-blocked-messages.enable = true;
        no-f1.enable = true;
        no-telemetry.enable = true;
        permissions-viewer.enable = true;
        platform-indicators.enable = true;
        read-all.enable = true;
        send-timestamps.enable = true;
        show-me-your-name.enable = true;
        taptap.enable = true;
        # closest matches for vencord plugins sunbird lacks:
        # taptap.enable = true; # messageClickActions
        # no-animations.enable = true; # noTypingAnimation
      };

      # converted from the old vesktop/vencord plugin set
      config.plugins.equicordPhoenix = lib.mkIf useEquicord {
        accountPanelServerProfile.enable = true;
        anonymiseFileNames.enable = true;
        betterGifPicker.enable = true;
        betterSettings.enable = true;
        callTimer.enable = true;
        clearUrls.enable = true;
        crashHandler.enable = true;
        decor.enable = true;
        favoriteEmojiFirst.enable = true;
        fixImagesQuality.enable = true;
        fixSpotifyEmbeds.enable = true;
        fullSearchContext.enable = true;
        imageZoom = {
          enable = true;
          size = 296.4405567221064;
          zoom = 2.60790180614639;
        };
        messageClickActions.enable = true;
        moreCommands.enable = true;
        newGuildSettings.enable = true;
        noBlockedMessages.enable = true;
        noDevtoolsWarning.enable = true;
        noF1.enable = true;
        noTrack.enable = true;
        noTypingAnimation.enable = true;
        noUnblockToJump.enable = true;
        onePingPerDm = {
          enable = true;
          allowMentions = true;
          allowEveryone = true;
        };
        openInApp.enable = true;
        permissionsViewer.enable = true;
        petPet.enable = true;
        pinDms = {
          enable = true;
          userBasedCategoryList = {
            "355235345601921025" = [
              {
                id = "lau3z579srl";
                name = "💜💜";
                color = 7419530;
                collapsed = false;
                channels = ["961556147645595648" "962926670145290250" "1302519691087974402" "1156151685337595926" "1411514688595824806"];
              }
              {
                id = "80h42v48e2p";
                name = "Polychat";
                color = 15844367;
                collapsed = false;
                channels = ["1334473584026058823" "1414567882951622816" "1418878967066136647" "1147442566325866586"];
              }
            ];
          };
        };
        platformIndicators.enable = true;
        previewMessage.enable = true;
        quickReply.enable = true;
        readAllNotificationsButton.enable = true;
        roleColorEverywhere.enable = true;
        sendTimestamps.enable = true;
        # vencord's "aboveActivity" has no Phoenix equivalent; using the default ("top")
        settings.enable = true;
        shikiCodeblocks = {
          enable = true;
          theme = "https://cdn.jsdelivr.net/gh/shikijs/textmate-grammars-themes@bc5436518111d87ea58eb56d97b3f9bec30e6b83/packages/tm-themes/themes/github-dark.json";
          tryDiscordHighlighter = "SECONDARY";
        };
        stickerPaste.enable = true;
        themeAttributes.enable = true;
        typingIndicator.enable = true;
        typingTweaks.enable = true;
        userMessagesPronouns.enable = true;
        usrbg.enable = true;
        vcNarrator.muteMessage = "{{USER}} Muted";
        voiceDownload.enable = true;
        voiceMessages.enable = true;
        volumeBooster.enable = true;
        whoReacted.enable = true;
        xsOverlay.enable = true;
        # previously enabled via sunbird
        showMeYourName.enable = true;
      };
    };
  };
}
