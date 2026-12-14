{inputs, ...}: {
  flake-file.inputs.nixcord = {
    url = "github:4evy/nixcord";
    group = "desktop";
  };
  flake.homeModules.discord = {...}: {
    imports = [
      inputs.nixcord.homeModules.nixcord
    ];

    programs.nixcord = {
      enable = true;
      discord.enable = false;
      discord.phoenix = {
        enable = true;
        sunbird = {
          enable = true;
          config.plugins = {
            anonymise-file-names.enable = true;
            call-timer.enable = true;
            clear-urls.enable = true;
            fix-embeds.enable = true;
            new-guild-settings.enable = true;
            no-blocked-messages.enable = true;
            no-f1.enable = true;
            permissions-viewer.enable = true;
            platform-indicators.enable = true;
            send-timestamps.enable = true;
            show-me-your-name.enable = true;
          };
        };
      };
      config = {
        # converted vesktop plugins
        plugins = {
          accountPanelServerProfile.enable = true;
          anonymiseFileNames.enable = true;
          betterGifPicker.enable = true;
          betterSettings.enable = true;
          callTimer.enable = true;
          clearUrls.enable = true;
          clientTheme.enable = true;
          crashHandler.enable = true;
          customRpc = {
            type = 0;
            timestampMode = 0;
          };
          decor.enable = true;
          disableDeepLinks.enable = true;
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
          moreUserTags = {
            tagSettings = {
              webhook = {};
              owner = {};
              administrator = {};
              moderatorStaff = {};
              moderator = {};
              voiceModerator = {};
            };
          };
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
          petpet.enable = true;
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
          settings = {
            enable = true;
            settingsLocation = "aboveActivity";
          };
          shikiCodeblocks = {
            enable = true;
            theme = "https://raw.githubusercontent.com/shikijs/shiki/0b28ad8ccfbf2615f2d9d38ea8255416b8ac3043/packages/shiki/themes/github-dark.json";
          };
          spotifyControls.enable = true;
          stickerPaste.enable = true;
          supportHelper.enable = true;
          themeAttributes.enable = true;
          typingIndicator.enable = true;
          typingTweaks.enable = true;
          userMessagesPronouns.enable = true;
          usrbg.enable = true;
          vcNarrator = {
            muteMessage = "{{USER}} Muted";
          };
          vencordToolbox.enable = true;
          voiceDownload.enable = true;
          voiceMessages.enable = true;
          volumeBooster.enable = true;
          webContextMenus = {
            addBack = true;
          };
          webKeybinds.enable = true;
          webScreenShareFixes.enable = true;
          whoReacted.enable = true;
          xsOverlay.enable = true;
        };
      };
      extraConfig.plugins = {
        permissionsViewer = {
          defaultPermissionsDropdownState = false;
        };
        shikiCodeblocks = {
          tryHljs = "SECONDARY";
        };
        userMessagesPronouns = {
          showInMessages = true;
          pronounSource = 0;
          showInProfile = true;
        };
        webScreenShareFixes = {
          experimentalAV1Support = false;
        };
      };
    };
  };
}
