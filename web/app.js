const INSTALLER_URL =
  "https://raw.githubusercontent.com/codershubinc/hemes-skills/main/install.sh";

const FALLBACK_MANIFEST = {
  version: 1,
  repository: "codershubinc/hemes-skills",
  skills: {
    "git-commit-conventions": {
      version: "1.0.0",
      author: "codershubinc",
      description:
        "Split working-tree changes into chronological, date-grouped Conventional Commits with automated multi-repo check and push helpers.",
      tags: ["git", "commits", "conventional-commits", "automation"],
      dependencies: ["bash", "git", "python3"],
      toolsets: ["terminal"],
      has_scripts: true,
    },
    todos: {
      version: "1.0.0",
      author: "codershubinc",
      description:
        "Manage personal todos (add, list, complete, update, delete) backed by local JSON storage.",
      tags: ["todos", "tasks", "productivity", "json"],
      dependencies: ["python3"],
      toolsets: ["terminal"],
      has_scripts: true,
    },
    "vscode-marketplace": {
      author: "codershubinc",
      description:
        "Fetch VS Code extension install counts, version, and rating from the Marketplace gallery API.",
      tags: ["vscode", "marketplace", "analytics", "extensions"],
      dependencies: ["python3"],
      toolsets: ["terminal"],
      has_scripts: true,
    },
  },
};

let allSkills = {};
let selectedSkills = new Set();
let currentMode = "selected";

const skillsGrid = document.getElementById("skills-grid");
const searchInput = document.getElementById("skill-search");
const installCmdEl = document.getElementById("install-command");
const selectedCountEl = document.getElementById("selected-count");
const copyBtn = document.getElementById("copy-command-btn");
const tabButtons = document.querySelectorAll(".tab-btn");

function updateCommand() {
  const base = `curl -fsSL ${INSTALLER_URL} | bash -s --`;
  let cmd = base;

  if (currentMode === "all") {
    cmd = `${base} --all`;
    selectedCountEl.textContent = `All ${Object.keys(allSkills).length} skill(s)`;
  } else if (currentMode === "list") {
    cmd = `${base} --list`;
    selectedCountEl.textContent = "Registry index";
  } else if (currentMode === "update") {
    cmd = `${base} --update`;
    selectedCountEl.textContent = "Installed skills";
  } else {
    const slugs = Array.from(selectedSkills).sort();
    if (slugs.length === 0) {
      cmd = `${base} <skill-name>`;
      selectedCountEl.textContent = "0 skills selected";
    } else {
      cmd = `${base} ${slugs.join(" ")}`;
      selectedCountEl.textContent = `${slugs.length} skill${slugs.length === 1 ? "" : "s"} selected`;
    }
  }

  installCmdEl.textContent = cmd;
}

function renderSkills(filterText = "") {
  const query = filterText.trim().toLowerCase();
  const entries = Object.entries(allSkills).sort(([a], [b]) => a.localeCompare(b));

  const filtered = entries.filter(([slug, meta]) => {
    if (!query) return true;
    const haystack = [
      slug,
      meta.author || "",
      meta.description || "",
      ...(meta.tags || []),
      ...(meta.dependencies || []),
    ]
      .join(" ")
      .toLowerCase();
    return haystack.includes(query);
  });

  skillsGrid.innerHTML = "";

  if (filtered.length === 0) {
    const empty = document.createElement("p");
    empty.className = "section-sub";
    empty.textContent = "No matching skills found.";
    skillsGrid.appendChild(empty);
    return;
  }

  for (const [slug, meta] of filtered) {
    const isSelected = selectedSkills.has(slug);
    const card = document.createElement("article");
    card.className = `skill-card${isSelected ? " selected" : ""}`;

    const top = document.createElement("div");
    top.className = "skill-top";

    const titleGroup = document.createElement("div");
    titleGroup.className = "skill-title-group";

    const nameEl = document.createElement("span");
    nameEl.className = "skill-slug";
    nameEl.textContent = slug;
    titleGroup.appendChild(nameEl);

    if (meta.author) {
      const authorEl = document.createElement("span");
      authorEl.className = "skill-author";
      authorEl.textContent = `by ${meta.author}`;
      titleGroup.appendChild(authorEl);
    }

    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "select-btn";
    btn.textContent = isSelected ? "Selected ✓" : "Select";
    btn.addEventListener("click", () => {
      if (selectedSkills.has(slug)) {
        selectedSkills.delete(slug);
      } else {
        selectedSkills.add(slug);
      }
      if (currentMode !== "selected") {
        currentMode = "selected";
        tabButtons.forEach((b) =>
          b.classList.toggle("active", b.dataset.mode === "selected")
        );
      }
      renderSkills(searchInput.value);
      updateCommand();
    });

    top.append(titleGroup, btn);

    const desc = document.createElement("p");
    desc.className = "skill-desc";
    desc.textContent = meta.description || "";

    const metaRow = document.createElement("div");
    metaRow.className = "skill-meta";

    for (const dep of meta.dependencies || []) {
      const depTag = document.createElement("span");
      depTag.className = "tag dep";
      depTag.textContent = `dep: ${dep}`;
      metaRow.appendChild(depTag);
    }

    for (const tag of meta.tags || []) {
      const tagEl = document.createElement("span");
      tagEl.className = "tag";
      tagEl.textContent = `#${tag}`;
      metaRow.appendChild(tagEl);
    }

    card.append(top, desc, metaRow);
    skillsGrid.appendChild(card);
  }
}

async function init() {
  let manifest = FALLBACK_MANIFEST;
  for (const url of ["./manifest.json", "../manifest.json"]) {
    try {
      const res = await fetch(url);
      if (res.ok) {
        manifest = await res.json();
        break;
      }
    } catch {
      // Fallback to next path or FALLBACK_MANIFEST when opened directly via file://
    }
  }

  allSkills = manifest.skills || {};
  const firstSkill = Object.keys(allSkills).sort()[0];
  if (firstSkill) {
    selectedSkills.add(firstSkill);
  }

  renderSkills();
  updateCommand();
}

searchInput.addEventListener("input", (e) => {
  renderSkills(e.target.value);
});

tabButtons.forEach((btn) => {
  btn.addEventListener("click", () => {
    currentMode = btn.dataset.mode;
    tabButtons.forEach((b) => b.classList.toggle("active", b === btn));
    updateCommand();
  });
});

copyBtn.addEventListener("click", async () => {
  try {
    await navigator.clipboard.writeText(installCmdEl.textContent);
    copyBtn.textContent = "Copied!";
    setTimeout(() => {
      copyBtn.textContent = "Copy";
    }, 1500);
  } catch {
    copyBtn.textContent = "Failed";
    setTimeout(() => {
      copyBtn.textContent = "Copy";
    }, 1500);
  }
});

init();
