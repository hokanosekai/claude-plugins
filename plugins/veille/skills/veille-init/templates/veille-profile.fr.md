---
title: Profil de pertinence veille
created: "{{date}}"
updated: "{{date}}"
type: {{note_type}}
description: Ce qui mérite une note, ce qui est présenté sans être creusé, ce qui est du bruit. Lu par le scoring de /veille.
tags: [veille, relevance]
---

# Profil de pertinence veille

Lu par `/veille` à chaque scoring. Régénérable avec `/veille-init --profile-only`.

## Stack & terrain

{{terrain}}

## Cible

{{target}}

## Haute pertinence (creuse, note vault)

{{high}}

## Aussi pertinent, hors-tech (présenter, ne pas creuser)

{{medium}}

## Bruit (basse pertinence)

{{low}}

## Poids par topic (indicatif)

| Topic | Poids |
|-------|-------|
{{topic_weights}}

## Langues des sources

{{languages}}
